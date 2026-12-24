import MetalKit
import SwiftUI

struct StageView: NSViewRepresentable {
    func makeCoordinator() -> StageRenderer { StageRenderer() }

    func makeNSView(context: Context) -> MTKView {
        let view = PassThroughMTKView(frame: .zero, device: context.coordinator.device)
        view.clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 1)
        view.colorPixelFormat = .bgra8Unorm
        view.depthStencilPixelFormat = .depth32Float
        view.sampleCount = 4
        view.framebufferOnly = true
        view.preferredFramesPerSecond = 30
        context.coordinator.attach(view)
        return view
    }

    func updateNSView(_ view: MTKView, context: Context) {}
}

// draws what the benchmark is doing: the real pictures from the 3d and video tests,
// and boards of blocks for the rest, where every block is a finished piece of work.
// light on purpose, so watching doesn't cost points
final class StageRenderer: NSObject, MTKViewDelegate {
    private struct Block {
        var place: SIMD4<Float> // middle, then glow
        var size: SIMD4<Float> // half the size, then how gold it is
        var tone: SIMD4<Float> // how white it is
    }

    private struct Stage {
        var matrix: simd_float4x4
        var eye: SIMD4<Float>
        var right: SIMD4<Float>
        var up: SIMD4<Float>
        var forward: SIMD4<Float>
        var info: SIMD4<Float> // width, height, light, number of blocks
    }

    let device = MTLCreateSystemDefaultDevice()!
    private let feed = BenchFeed.shared
    private var queue: MTLCommandQueue?
    private var blockPipe, skyPipe, picturePipe, filmPipe, framePipe: MTLRenderPipelineState?
    private var solid, flat: MTLDepthStencilState?
    private var buffers: [MTLBuffer] = []
    private var number = 0
    private let inFlight = DispatchSemaphore(value: 3)

    private var act: BenchFeed.Act?
    private var id = -1
    private var shown: [Double] = [] // the lanes, eased so blocks don't jump
    private var level = 0.0 // fades each act in and out
    private var last = 0.0
    private let start = ProcessInfo.processInfo.systemUptime
    private let cores = ProcessInfo.processInfo.activeProcessorCount
    private static let columns = 32, rows = 16

    // the gpu test's blocks spread from the middle
    private let ripple: [Int] = {
        let far = (0..<512).map { hypot(Double($0 % 32) - 15.5, Double($0 / 32) - 7.5) }
        var rank = Array(repeating: 0, count: 512)
        for (place, i) in (0..<512).sorted(by: { far[$0] < far[$1] }).enumerated() { rank[i] = place }
        return rank
    }()

    func attach(_ view: MTKView) {
        view.delegate = self
        queue = device.makeCommandQueue()
        guard let library = try? device.makeLibrary(source: ChipShader.source + stageShader, options: nil) else { return }
        func pipe(_ vertex: String, _ fragment: String, blend: Bool = false) -> MTLRenderPipelineState? {
            let desc = MTLRenderPipelineDescriptor()
            desc.vertexFunction = library.makeFunction(name: vertex)
            desc.fragmentFunction = library.makeFunction(name: fragment)
            desc.rasterSampleCount = view.sampleCount
            desc.depthAttachmentPixelFormat = view.depthStencilPixelFormat
            let color = desc.colorAttachments[0]!
            color.pixelFormat = view.colorPixelFormat
            color.isBlendingEnabled = blend
            color.sourceRGBBlendFactor = .one
            color.destinationRGBBlendFactor = .oneMinusSourceAlpha
            return try? device.makeRenderPipelineState(descriptor: desc)
        }
        blockPipe = pipe("block_vertex", "block_fragment")
        skyPipe = pipe("scene_vertex", "sky_fragment")
        picturePipe = pipe("scene_vertex", "picture_fragment")
        filmPipe = pipe("scene_vertex", "film_fragment")
        framePipe = pipe("frame_vertex", "frame_fragment", blend: true)

        let depth = MTLDepthStencilDescriptor()
        depth.depthCompareFunction = .less
        depth.isDepthWriteEnabled = true
        solid = device.makeDepthStencilState(descriptor: depth)
        flat = device.makeDepthStencilState(descriptor: MTLDepthStencilDescriptor())
        buffers = (0..<3).compactMap { _ in device.makeBuffer(length: MemoryLayout<Block>.stride * 1024, options: .storageModeShared) }
    }

    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}

    func draw(in view: MTKView) {
        guard let window = view.window, window.occlusionState.contains(.visible), let queue, !buffers.isEmpty,
              inFlight.wait(timeout: .now()) == .success else { return }
        let now = ProcessInfo.processInfo.systemUptime
        let dt = min(now - last, 0.1)
        last = now

        let (state, picture, heights) = feed.read()
        if state.act != nil, state.id != id {
            id = state.id
            act = state.act
            shown = state.lanes
            level = 0
        }
        level += ((state.act == nil ? 0 : 1) - level) * (1 - exp(-dt * 6))
        for i in shown.indices where i < state.lanes.count && state.act != nil {
            shown[i] += (state.lanes[i] - shown[i]) * (1 - exp(-dt * 14))
        }
        // slower while the gpu does raw math: every frame here comes out of its score
        let rate = act == .scene || act == .video ? 60 : act == .batches ? 24 : 30
        if view.preferredFramesPerSecond != rate { view.preferredFramesPerSecond = rate }

        guard let pass = view.currentRenderPassDescriptor, let drawable = view.currentDrawable,
              let commands = queue.makeCommandBuffer(), let encoder = commands.makeRenderCommandEncoder(descriptor: pass) else {
            inFlight.signal()
            return
        }
        let size = SIMD2<Float>(Float(view.drawableSize.width), Float(view.drawableSize.height))
        var stage = camera(size, time: now - start)
        encoder.setDepthStencilState(flat)

        // stars behind the boards, and in the breaks
        let pictured = act == .picture || act == .scene || act == .video
        if !pictured || picture == nil, let skyPipe {
            encoder.setRenderPipelineState(skyPipe)
            encoder.setFragmentBytes(&stage, length: MemoryLayout<Stage>.stride, index: 0)
            encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        }

        switch act {
        case .picture, .scene:
            guard let picture, let picturePipe else { break }
            encoder.setRenderPipelineState(picturePipe)
            encoder.setFragmentTexture(picture, index: 0)
            encoder.setFragmentBytes(&stage, length: MemoryLayout<Stage>.stride, index: 0)
            encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
            if act == .picture { drawFrames(encoder, state.tiles, &stage) }
        case .video:
            guard let picture, let filmPipe else { break }
            var run = Float(shown.first ?? 0)
            encoder.setRenderPipelineState(filmPipe)
            encoder.setFragmentTexture(picture, index: 0)
            encoder.setFragmentBytes(&stage, length: MemoryLayout<Stage>.stride, index: 0)
            encoder.setFragmentBytes(&run, length: 4, index: 1)
            encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        default:
            guard let blockPipe else { break }
            let list = blocks(heights)
            let buffer = buffers[number % buffers.count]
            let count = min(list.count, buffer.length / MemoryLayout<Block>.stride)
            guard count > 0 else { break }
            list.withUnsafeBytes { buffer.contents().copyMemory(from: $0.baseAddress!, byteCount: count * MemoryLayout<Block>.stride) }
            stage.info.w = Float(count)
            encoder.setRenderPipelineState(blockPipe)
            encoder.setDepthStencilState(solid)
            encoder.setVertexBuffer(buffer, offset: 0, index: 0)
            encoder.setVertexBytes(&stage, length: MemoryLayout<Stage>.stride, index: 1)
            encoder.setFragmentBytes(&stage, length: MemoryLayout<Stage>.stride, index: 0)
            // everything twice: the second time upside down, as the reflection in the floor
            encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 36, instanceCount: count * 2)
        }
        number += 1
        encoder.endEncoding()
        commands.present(drawable)
        commands.addCompletedHandler { [inFlight] _ in inFlight.signal() }
        commands.commit()
    }

    // MARK: the boards

    private func blocks(_ heights: [Float]) -> [Block] {
        guard let act else { return [] }
        let done = shown.first ?? 0
        switch act {
        case .threads: return lanes()
        case .batches: return board(done, order: ripple, heights: nil)
        case .matrix: return board(done, order: nil, heights: heights.count == 512 ? heights : nil)
        case .copy: return copies(done)
        case .write: return board(done, order: nil, heights: nil)
        case .read: return board(done + 512, order: nil, heights: nil)
        case .picture, .scene, .video: return []
        }
    }

    // one lane per core, blocks light up as its thread gets through the work
    private func lanes() -> [Block] {
        let rows = max(cores, shown.count), width = 6.9 / Double(Self.columns), depth = min(0.42, 3.5 / Double(rows))
        var out: [Block] = []
        for row in 0..<rows {
            // a thread on its own gets the lane in the middle
            let lane = shown.count == 1 ? (row == rows / 2 ? 0 : -1) : row
            let head = lane >= 0 && lane < shown.count ? shown[lane] : 0
            for column in 0..<Self.columns {
                let since = head - Double(column)
                let age = since.truncatingRemainder(dividingBy: Double(Self.columns))
                let lit = since > 0 ? min(age * 2, 1) * exp(-age / 9) : 0
                let tall = (0.03 + 0.36 * lit) * level
                out.append(Block(place: at((Double(column) - 15.5) * width, tall, (Double(row) - Double(rows - 1) / 2) * depth,
                                           since > 0 ? exp(-age / 1.6) * 0.8 : 0),
                                 size: SIMD4(Float(width * 0.43), Float(tall), Float(depth * 0.40), Float(min(lit * 2.2, 1))),
                                 tone: .zero))
            }
        }
        return out
    }

    // a wall of blocks: dark, then gold, then white, then gold again, lap after lap
    private func board(_ done: Double, order: [Int]?, heights: [Float]?) -> [Block] {
        let cell = 6.9 / Double(Self.columns)
        return (0..<512).map { i in
            let since = done - Double(order?[i] ?? i)
            let laps = since > 0 ? Int(since / 512) + 1 : 0
            let fresh = since > 0 ? min(since.truncatingRemainder(dividingBy: 512) / 16, 1) : 1
            let before = laps > 1 || (laps == 1 && fresh == 1) ? 1.0 : fresh
            let gold = laps == 0 ? 0 : laps % 2 == 1 ? fresh : 1 - fresh
            let white = laps < 1 ? 0 : laps % 2 == 0 ? fresh : laps > 1 ? 1 - fresh : 0
            let rest = laps == 0 ? 0.025 : 0.05 + (heights.map { 0.42 * Double($0[i]) } ?? 0) * before
            let tall = (rest + (laps > 0 ? sin(fresh * .pi) * 0.22 : 0)) * level
            return Block(place: at((Double(i % 32) - 15.5) * cell, tall, (Double(i / 32) - 7.5) * cell,
                                   laps > 0 ? pow(1 - fresh, 2) * 0.9 : 0),
                         size: SIMD4(Float(cell * 0.43), Float(tall), Float(cell * 0.43), Float(gold)),
                         tone: SIMD4(Float(white), 0, 0, 0))
        }
    }

    // blocks fly from one side to the other, and back once they're all across
    private func copies(_ done: Double) -> [Block] {
        let cell = 0.2, apart = 1.95
        var out: [Block] = []
        for i in 0..<256 {
            let x = (Double(i % 16) - 7.5) * cell, z = (Double(i / 16) - 7.5) * cell
            for side in [-apart, apart] {
                out.append(Block(place: at(side + x, 0.012 * level, z, 0),
                                 size: SIMD4(Float(cell * 0.43), Float(0.012 * level), Float(cell * 0.43), 0), tone: .zero))
            }
            let since = done - Double(i)
            let trips = since > 0 ? Int(since / 256) + 1 : 0
            let way = since > 0 ? min(since.truncatingRemainder(dividingBy: 256) / 44, 1) : 1
            let ease = way * way * (3 - 2 * way)
            let from = trips % 2 == 1 ? -apart : apart
            let middle = trips == 0 ? -apart : from + (-2 * from) * ease
            let lift = sin(way * .pi)
            let tall = 0.07 * level
            out.append(Block(place: at(middle + x, 0.024 + tall + lift * 1.15, z, lift * 0.45),
                             size: SIMD4(Float(cell * 0.41), Float(tall), Float(cell * 0.41), 1), tone: .zero))
        }
        return out
    }

    private func at(_ x: Double, _ y: Double, _ z: Double, _ glow: Double) -> SIMD4<Float> {
        SIMD4(Float(x), Float(y), Float(z), Float(glow))
    }

    // corner marks round the squares the cores are drawing
    private func drawFrames(_ encoder: MTLRenderCommandEncoder, _ tiles: [Int], _ stage: inout Stage) {
        guard let framePipe else { return }
        let view = stage.info.x / stage.info.y, own = Float(PictureWork.width) / Float(PictureWork.height)
        let scale = SIMD2<Float>(max(own / view, 1), max(view / own, 1)) // the same crop the picture gets
        let w = 2 / Float(PictureWork.columns), h = 2 / Float(PictureWork.rows)
        var rects = tiles.filter { $0 >= 0 }.map { tile -> SIMD4<Float> in
            let x = Float(tile % PictureWork.columns) * w - 1, y = 1 - Float(tile / PictureWork.columns) * h
            return SIMD4(x * scale.x, (y - h) * scale.y, (x + w) * scale.x, y * scale.y)
        }
        guard !rects.isEmpty, rects.count <= 128 else { return }
        encoder.setRenderPipelineState(framePipe)
        encoder.setVertexBytes(&rects, length: MemoryLayout<SIMD4<Float>>.stride * rects.count, index: 0)
        encoder.setVertexBytes(&stage, length: MemoryLayout<Stage>.stride, index: 1)
        encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4, instanceCount: rects.count)
    }

    // sways slowly in front of the board
    private func camera(_ size: SIMD2<Float>, time: Double) -> Stage {
        let aspect = size.x / max(size.y, 1)
        let turn = Float(sin(time * 0.35) * 0.22)
        let far = 10.4 * max(1.45 / aspect, 1)
        let eye = SIMD3<Float>(sin(turn) * far * 0.84, far * 0.55, cos(turn) * far * 0.84)
        let forward = simd_normalize(SIMD3<Float>(0, 0.05, 0) - eye)
        let right = simd_normalize(simd_cross(forward, SIMD3(0, 1, 0)))
        let up = simd_cross(right, forward)
        let zoom: Float = 3.2, near: Float = 0.5, deep: Float = 40

        let look = simd_float4x4(rows: [SIMD4(right, -simd_dot(right, eye)), SIMD4(up, -simd_dot(up, eye)),
                                        SIMD4(-forward, simd_dot(forward, eye)), SIMD4(0, 0, 0, 1)])
        let lens = simd_float4x4(rows: [SIMD4(zoom / aspect, 0, 0, 0), SIMD4(0, zoom, 0, 0),
                                        SIMD4(0, 0, deep / (near - deep), near * deep / (near - deep)), SIMD4(0, 0, -1, 0)])
        return Stage(matrix: lens * look, eye: SIMD4(eye, 1), right: SIMD4(right * aspect / zoom, 0),
                     up: SIMD4(up / zoom, 0), forward: SIMD4(forward, 0),
                     info: SIMD4(size.x, size.y, Float(level), 0))
    }
}

// goes after ChipShader, so the blocks get the same lights and gold as the chip
private let stageShader = """

struct Block { float4 place; float4 size; float4 tone; };

struct Stage {
    float4x4 matrix;
    float4 eye;
    float4 right;
    float4 up;
    float4 forward;
    float4 info;
};

struct BlockOut {
    float4 position [[position]];
    float3 world;
    float3 local;
    float3 half_ [[flat]];
    float3 normal [[flat]];
    float glow [[flat]];
    float gold [[flat]];
    float white [[flat]];
    float mirror [[flat]];
};

vertex BlockOut block_vertex(uint vid [[vertex_id]], uint iid [[instance_id]],
                             const device Block *blocks [[buffer(0)]], constant Stage &s [[buffer(1)]]) {
    uint count = uint(s.info.w);
    Block b = blocks[iid % count];
    float mirror = iid >= count ? -1.0 : 1.0;

    // six faces, two triangles each
    uint face = vid / 6, corner = vid % 6;
    float2 q = corner == 0 ? float2(-1, -1) : corner == 1 || corner == 3 ? float2(1, -1)
             : corner == 2 || corner == 5 ? float2(-1, 1) : float2(1, 1);
    float way = face & 1 ? -1.0 : 1.0;
    float3 p, n;
    if (face < 2) { p = float3(way, q); n = float3(way, 0, 0); }
    else if (face < 4) { p = float3(q.x, way, q.y); n = float3(0, way, 0); }
    else { p = float3(q, way); n = float3(0, 0, way); }

    BlockOut o;
    o.local = p * b.size.xyz;
    o.world = b.place.xyz + o.local;
    o.normal = n;
    o.half_ = b.size.xyz;
    o.glow = b.place.w;
    o.gold = b.size.w;
    o.white = b.tone.x;
    o.mirror = mirror;
    o.position = s.matrix * float4(o.world.x, o.world.y * mirror, o.world.z, 1);
    return o;
}

fragment float4 block_fragment(BlockOut in [[stage_in]], constant Stage &s [[buffer(0)]]) {
    // round the edges off a little: they catch the light
    float3 n = in.normal;
    float3 room = in.half_ - abs(in.local) + abs(n) * 10;
    float edge = min(room.x, min(room.y, room.z));
    float3 lean = float3(room.x <= edge, room.y <= edge, room.z <= edge) * sign(in.local);
    n = normalize(n + lean * smoothstep(0.016, 0.0, edge) * 0.8);

    float3 eye = float3(s.eye.x, s.eye.y * in.mirror, s.eye.z);
    float3 v = normalize(in.world - eye);
    float3 r = reflect(v, n);
    float metal = max(in.gold, in.white);
    float3 white = float3(0.86, 0.87, 0.90);
    float3 base = float3(0.020) + float3(1.0, 0.60, 0.07) * in.gold + white * in.white;
    float sun = max(dot(n, float3(-0.36, 0.80, 0.48)), 0.0);
    float face = pow(1 - max(dot(n, -v), 0.0), 5.0);
    float3 c = base * (0.04 + 0.30 * sun);
    // a soft light overhead and a low one behind, like the chip's but simpler
    float2 q = r.xz / max(r.y, 0.05);
    float lamp = 0.62 * smoothstep(1.5, 0.2, abs(q.x + 0.3)) * smoothstep(1.9, 0.3, abs(q.y + 0.7)) * step(0.0, r.y);
    lamp += 0.30 * smoothstep(0.35, 0.0, abs(r.y - 0.15)) * smoothstep(0.1, 1.0, -r.z) + 0.05 * max(r.y, 0.0);
    c += mix(float3(0.05 + 0.4 * face), base, metal) * lamp;
    c += mix(float3(1.0, 0.56, 0.05), white, in.white) * in.glow * 0.7;
    c *= 0.45 + 0.55 * smoothstep(0.0, 0.16, in.world.y); // darker near the floor
    if (in.mirror < 0) c *= 0.20 * exp(-4.5 * in.world.y);
    return float4(finish(c * s.info.z, float2(0)), 1);
}

fragment float4 sky_fragment(Out in [[stage_in]], constant Stage &s [[buffer(0)]]) {
    float3 rd = normalize(s.forward.xyz + s.right.xyz * in.uv.x + s.up.xyz * in.uv.y);
    // the camera looks down, so these are stars in a black glass floor
    float2 g = rd.xz / max(abs(rd.y), 0.05) * 9, cell = floor(g);
    float r = hash(cell);
    if (r < 0.88) return float4(0, 0, 0, 1);
    float2 at = (float2(hash(cell + 7.1), hash(cell + 3.7)) - 0.5) * 0.6;
    float star = smoothstep(0.055 * r, 0.0, length(g - cell - 0.5 - at)) * (0.2 + 0.6 * hash(cell + 1.3));
    return float4(float3(star), 1);
}

// fills the window with the picture and crops what sticks out
fragment float4 picture_fragment(Out in [[stage_in]], constant Stage &s [[buffer(0)]],
                                 texture2d<float> picture [[texture(0)]]) {
    constexpr sampler smooth(filter::linear, address::clamp_to_edge);
    float view = s.info.x / s.info.y, own = float(picture.get_width()) / float(picture.get_height());
    float2 p = in.uv * float2(min(view / own, 1.0), min(own / view, 1.0));
    return float4(picture.sample(smooth, float2(p.x, -p.y) * 0.5 + 0.5).rgb * s.info.z, 1);
}

// the frame in the encoder, on a strip of film that moves along with the frames
fragment float4 film_fragment(Out in [[stage_in]], constant Stage &s [[buffer(0)]], constant float &run [[buffer(1)]],
                              texture2d<float> picture [[texture(0)]]) {
    constexpr sampler smooth(filter::linear, address::clamp_to_edge);
    float2 p = in.uv * float2(s.info.x / s.info.y, 1);
    float wide = min(s.info.x / s.info.y * 0.70, 0.98), high = wide * 9 / 16, px = 2 / s.info.y;
    p.y += 0.115;
    float2 inside = float2(wide, high) - abs(p);
    float3 c = 0;
    if (min(inside.x, inside.y) > 0) {
        c = picture.sample(smooth, float2(p.x / wide, -p.y / high) * 0.5 + 0.5).rgb;
    } else if (abs(p.y) < high + 0.13) {
        c = float3(0.035);
        // the holes along both edges
        float2 hole = float2(fract((p.x + run * 0.012) / 0.11) * 0.11 - 0.055, abs(p.y) - high - 0.065);
        float2 d = abs(hole) - float2(0.030, 0.030) + 0.010;
        float out = length(max(d, 0.0)) + min(max(d.x, d.y), 0.0) - 0.010;
        c = mix(c, float3(0.85), smoothstep(px, -px, out));
        c *= smoothstep(s.info.x / s.info.y, s.info.x / s.info.y - 0.35, abs(p.x));
    }
    return float4(c * s.info.z, 1);
}

struct FrameOut { float4 position [[position]]; float2 at; float2 size [[flat]]; };

vertex FrameOut frame_vertex(uint vid [[vertex_id]], uint iid [[instance_id]],
                             constant float4 *rects [[buffer(0)]], constant Stage &s [[buffer(1)]]) {
    float4 r = rects[iid];
    float2 q = float2(vid & 1, vid >> 1);
    FrameOut o;
    o.position = float4(mix(r.xy, r.zw, q), 0, 1);
    o.size = (r.zw - r.xy) * 0.5 * s.info.xy;
    o.at = q * o.size;
    return o;
}

fragment float4 frame_fragment(FrameOut in [[stage_in]]) {
    float2 d = min(in.at, in.size - in.at);
    float line = max(in.size.y * 0.022, 2.0), arm = in.size.y * 0.24;
    bool on = min(d.x, d.y) < line && max(d.x, d.y) < arm;
    float3 sun = float3(1.0, 0.776, 0.102);
    return on ? float4(sun, 1) : float4(sun * 0.05, 0.05);
}
"""

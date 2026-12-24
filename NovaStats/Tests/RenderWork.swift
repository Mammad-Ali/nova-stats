import Foundation
import Metal
import simd

private func now() -> Double { ProcessInfo.processInfo.systemUptime }

// every core draws the same 3d picture, one square at a time. each pass over the
// picture sends 16 more rays through every pixel, so it gets cleaner as it goes
enum PictureWork {
    static let width = 1600
    static let height = 900
    static let tile = 100
    static let rays = 16
    static var columns: Int { width / tile }
    static var rows: Int { height / tile }

    // from the middle outwards
    private static let order: [Int] = (0..<columns * rows).sorted { far($0) < far($1) }

    private static func far(_ i: Int) -> Double {
        let x = Double(i % columns) - Double(columns - 1) / 2, y = Double(i / columns) - Double(rows - 1) / 2
        return x * x + y * y * 1.6 + Double(i) * 1e-4
    }

    // millions of rays a second. runs whole passes until `seconds` are over
    static func run(threads: Int, seconds: Double, device: MTLDevice?) -> Double? {
        let feed = BenchFeed.shared
        feed.begin(.picture)
        let desc = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba8Unorm, width: width, height: height, mipmapped: false)
        desc.storageMode = .shared
        desc.usage = .shaderRead
        let texture = device?.makeTexture(descriptor: desc)
        let black = [UInt8](repeating: 0, count: width * height * 4)
        texture?.replace(region: MTLRegionMake2D(0, 0, width, height), mipmapLevel: 0, withBytes: black, bytesPerRow: width * 4)
        feed.show(texture)

        let light = UnsafeMutablePointer<SIMD3<Float>>.allocate(capacity: width * height)
        light.initialize(repeating: .zero, count: width * height)
        defer { light.deallocate() }

        let lock = NSLock()
        var next = 0
        var finished = false
        let tiles = order.count
        let camera = ChipScene.Camera(angle: 0.72)
        let begin = now()

        // the next square, or nil once a whole pass is done and the time is up
        func take() -> Int? {
            lock.lock(); defer { lock.unlock() }
            if next > 0 && next % tiles == 0 && now() - begin >= seconds { finished = true }
            if finished { return nil }
            defer { next += 1 }
            return next
        }

        let group = DispatchGroup()
        for worker in 0..<threads {
            group.enter()
            let thread = Thread {
                var bytes = [UInt8](repeating: 255, count: tile * tile * 4)
                while !feed.cancelled, let job = take() {
                    let square = order[job % tiles], pass = job / tiles
                    feed.setTile(square, worker: worker, pass: pass)
                    draw(square, pass: pass, camera: camera, light: light, bytes: &bytes)
                    let corner = MTLRegionMake2D(square % columns * tile, square / columns * tile, tile, tile)
                    texture?.replace(region: corner, mipmapLevel: 0, withBytes: bytes, bytesPerRow: tile * 4)
                    feed.add(Double(tile * tile * rays))
                }
                feed.setTile(-1, worker: worker, pass: 0)
                group.leave()
            }
            thread.qualityOfService = .userInitiated
            thread.stackSize = 1 << 20
            thread.start()
        }
        group.wait()
        guard !feed.cancelled else { return nil }
        return Double(next * tile * tile * rays) / (now() - begin) / 1e6
    }

    @inline(never)
    private static func draw(_ square: Int, pass: Int, camera: ChipScene.Camera,
                             light: UnsafeMutablePointer<SIMD3<Float>>, bytes: inout [UInt8]) {
        let left = square % columns * tile, top = square / columns * tile
        let w = Float(width), h = Float(height)
        let share = 1 / Float((pass + 1) * rays)
        for y in 0..<tile {
            for x in 0..<tile {
                let px = left + x, py = top + y, i = py * width + px
                var dice = Dice(px, py, pass)
                for _ in 0..<rays {
                    let u = (Float(px) + dice.roll()) / w * 2 - 1, v = 1 - (Float(py) + dice.roll()) / h * 2
                    let turn = dice.roll() * 2 * .pi, out = dice.roll().squareRoot() * 0.035
                    light[i] += ChipScene.sample(camera, x: u, y: v, aspect: w / h,
                                                 lens: SIMD2(cos(turn), sin(turn)) * out, time: 3.1)
                }
                let c = ChipScene.finish(light[i] * share, x: Float(px) / w * 2 - 1, y: 1 - Float(py) / h * 2) * 255
                let b = (y * tile + x) * 4
                bytes[b] = UInt8(c.x)
                bytes[b + 1] = UInt8(c.y)
                bytes[b + 2] = UInt8(c.z)
            }
        }
    }

    // random enough, and the same on every run
    private struct Dice {
        var x: UInt32

        init(_ a: Int, _ b: Int, _ c: Int) {
            x = UInt32(truncatingIfNeeded: a &* 73_856_093 ^ b &* 19_349_663 ^ (c + 1) &* 83_492_791) | 1
            for _ in 0..<3 { _ = roll() }
        }

        mutating func roll() -> Float {
            x ^= x << 13
            x ^= x >> 17
            x ^= x << 5
            return Float(x >> 8) / Float(1 << 24)
        }
    }
}

// the gpu flies round the same chip in real time, as many frames as it can.
// always 2560 x 1440, so the size of the window doesn't change the score
final class SceneWork {
    static let width = 2560
    static let height = 1440

    private struct View {
        var size: SIMD2<Float>
        var time: Float
        var angle: Float
    }

    let device: MTLDevice
    private let queue: MTLCommandQueue
    private let pipeline: MTLRenderPipelineState

    init?() {
        guard let device = MTLCreateSystemDefaultDevice(), let queue = device.makeCommandQueue(),
              let library = try? device.makeLibrary(source: ChipShader.source, options: nil) else { return nil }
        let desc = MTLRenderPipelineDescriptor()
        desc.vertexFunction = library.makeFunction(name: "scene_vertex")
        desc.fragmentFunction = library.makeFunction(name: "scene_fragment")
        desc.colorAttachments[0].pixelFormat = .bgra8Unorm
        guard let pipeline = try? device.makeRenderPipelineState(descriptor: desc) else { return nil }
        self.device = device
        self.queue = queue
        self.pipeline = pipeline
    }

    func makeTexture(width: Int = SceneWork.width, height: Int = SceneWork.height) -> MTLTexture? {
        let desc = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: width, height: height, mipmapped: false)
        desc.usage = [.renderTarget, .shaderRead]
        desc.storageMode = .private
        return device.makeTexture(descriptor: desc)
    }

    // adds one picture of the scene to a command buffer
    func encode(into texture: MTLTexture, time: Double, angle: Double, commands: MTLCommandBuffer) -> Bool {
        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = texture
        pass.colorAttachments[0].loadAction = .dontCare
        pass.colorAttachments[0].storeAction = .store
        guard let encoder = commands.makeRenderCommandEncoder(descriptor: pass) else { return false }
        var view = View(size: SIMD2(Float(texture.width), Float(texture.height)), time: Float(time), angle: Float(angle))
        encoder.setRenderPipelineState(pipeline)
        encoder.setFragmentBytes(&view, length: MemoryLayout<View>.stride, index: 0)
        encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        encoder.endEncoding()
        return true
    }

    // frames a second over one full turn round the chip, after a second of warm-up
    func run(seconds: Double) -> Double? {
        let feed = BenchFeed.shared
        // three on the gpu, the newest finished one and the one still on screen
        let textures = (0..<6).compactMap { _ in makeTexture() }
        guard textures.count == 6 else { return nil }
        feed.begin(.scene)
        let counter = WorkCounter()
        let slots = 3
        let inFlight = DispatchSemaphore(value: slots)
        var number = 0
        let begin = now()

        func drawUntil(_ end: Double) {
            while now() < end && !feed.cancelled {
                inFlight.wait()
                let texture = textures[number % textures.count]
                number += 1
                let t = now() - begin
                guard let commands = queue.makeCommandBuffer(),
                      encode(into: texture, time: t, angle: 0.72 + (t - 1) / seconds * 2 * .pi, commands: commands) else {
                    inFlight.signal()
                    return
                }
                commands.addCompletedHandler { _ in
                    counter.add(1)
                    feed.add(1)
                    feed.show(texture)
                    inFlight.signal()
                }
                commands.commit()
            }
        }

        drawUntil(begin + 1)
        _ = counter.take()
        let start = now()
        drawUntil(start + seconds)
        let frames = counter.take()
        let took = now() - start
        for _ in 0..<slots { inFlight.wait() }
        for _ in 0..<slots { inFlight.signal() }
        return feed.cancelled ? nil : frames / took
    }
}

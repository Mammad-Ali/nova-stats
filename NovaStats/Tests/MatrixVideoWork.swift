import Accelerate
import CoreMedia
import Foundation
import Metal
import VideoToolbox

private func now() -> Double { ProcessInfo.processInfo.systemUptime }

// single-precision matrix multiply through Accelerate, which runs it on the
// chip's matrix units: the kind of math AI and photo apps lean on
enum MatrixWork {
    static let n = 2048

    // trillions of float operations a second, per round
    static func rounds(count: Int, seconds: Double) -> [Double] {
        let size = n * n
        var a = [Float](repeating: 0, count: size)
        var b = [Float](repeating: 0, count: size)
        var c = [Float](repeating: 0, count: size)
        for i in 0..<size {
            a[i] = Float(i % 97) * 0.01
            b[i] = Float(i % 89) * 0.01
        }
        let dim = Int32(n)
        func multiply() {
            cblas_sgemm(CblasRowMajor, CblasNoTrans, CblasNoTrans, dim, dim, dim, 1, a, dim, b, dim, 0, &c, dim)
        }
        let flops = 2 * Double(n) * Double(n) * Double(n)
        let feed = BenchFeed.shared
        multiply()
        feed.setHeights(preview(c))
        feed.begin(.matrix)
        let warm = now()
        while now() - warm < 1 {
            multiply()
            feed.add(flops)
        }

        var out: [Double] = []
        for _ in 0..<count where !feed.cancelled {
            var calls = 0
            let begin = now()
            repeat {
                multiply()
                feed.add(flops)
                calls += 1
            } while now() - begin < seconds && !feed.cancelled
            out.append(Double(calls) * flops / (now() - begin) / 1e12)
        }
        withExtendedLifetime(c) {}
        return out
    }

    // 32 x 16 numbers picked from the result, as heights from 0 to 1
    private static func preview(_ c: [Float]) -> [Float] {
        let picked = (0..<512).map { c[($0 / 32) * (n / 16) * n + ($0 % 32) * (n / 32)] }
        let low = picked.min() ?? 0, high = picked.max() ?? 1
        return picked.map { ($0 - low) / max(high - low, 1e-6) }
    }
}

// 4k hevc through the hardware video encoder, as fast as it goes. the clip is a
// flight round the 3d chip, drawn by the gpu just ahead of the encoder
enum VideoWork {
    static let width = 3840
    static let height = 2160

    // frames a second, per round
    static func rounds(count: Int, seconds: Double, scene: SceneWork) -> [Double] {
        var made: VTCompressionSession?
        let spec = [kVTVideoEncoderSpecification_RequireHardwareAcceleratedVideoEncoder: true] as CFDictionary
        VTCompressionSessionCreate(allocator: nil, width: Int32(width), height: Int32(height),
                                   codecType: kCMVideoCodecType_HEVC, encoderSpecification: spec,
                                   imageBufferAttributes: nil, compressedDataAllocator: nil,
                                   outputCallback: nil, refcon: nil, compressionSessionOut: &made)
        guard let session = made else { return [] }
        defer { VTCompressionSessionInvalidate(session) }
        VTSessionSetProperty(session, key: kVTCompressionPropertyKey_RealTime, value: kCFBooleanFalse)
        VTSessionSetProperty(session, key: kVTCompressionPropertyKey_AllowFrameReordering, value: kCFBooleanFalse)
        VTSessionSetProperty(session, key: kVTCompressionPropertyKey_ProfileLevel, value: kVTProfileLevel_HEVC_Main_AutoLevel)
        VTCompressionSessionPrepareToEncodeFrames(session)

        let feed = BenchFeed.shared
        // up to 8 on their way, one more for the screen to show and one spare
        let slots = 8
        guard let film = Film(scene: scene, frames: slots + 2) else { return [] }
        feed.begin(.video)
        let counter = WorkCounter()
        let inFlight = DispatchSemaphore(value: slots)
        var number = 0
        func encodeUntil(_ end: Double) {
            while now() < end && !feed.cancelled {
                inFlight.wait()
                let time = CMTime(value: Int64(number), timescale: 60)
                let sent = film.draw(number) { frame, picture in
                    let status = VTCompressionSessionEncodeFrame(session, imageBuffer: frame, presentationTimeStamp: time,
                                                                 duration: CMTime(value: 1, timescale: 60),
                                                                 frameProperties: nil, infoFlagsOut: nil) { _, _, _ in
                        counter.add(1)
                        feed.add(1)
                        feed.show(picture)
                        inFlight.signal()
                    }
                    if status != noErr { inFlight.signal() }
                }
                number += 1
                if !sent { inFlight.signal() }
            }
        }

        encodeUntil(now() + 1) // warm up
        _ = counter.take()
        var out: [Double] = []
        var begin = now()
        for _ in 0..<count where !feed.cancelled {
            encodeUntil(begin + seconds)
            let done = counter.take()
            let end = now()
            out.append(done / (end - begin))
            begin = end
        }
        // wait for every frame, so the semaphore is back to where it started
        for _ in 0..<slots { inFlight.wait() }
        for _ in 0..<slots { inFlight.signal() }
        return out
    }
}

// draws the clip: the scene in 1600 x 900, stretched into 4k video frames
private final class Film {
    private struct Frame {
        var picture: MTLTexture
        var pixels: CVPixelBuffer
        var luma: MTLTexture
        var chroma: MTLTexture
    }

    private let scene: SceneWork
    private let queue: MTLCommandQueue
    private let pipeline: MTLComputePipelineState
    private var frames: [Frame] = []

    init?(scene: SceneWork, frames count: Int) {
        guard let queue = scene.device.makeCommandQueue(),
              let library = try? scene.device.makeLibrary(source: Film.shader, options: nil),
              let function = library.makeFunction(name: "to_video"),
              let pipeline = try? scene.device.makeComputePipelineState(function: function) else { return nil }
        self.scene = scene
        self.queue = queue
        self.pipeline = pipeline
        frames = (0..<count).compactMap { _ in makeFrame() }
        guard frames.count == count else { return nil }
    }

    private func makeFrame() -> Frame? {
        var made: CVPixelBuffer?
        let attributes = [kCVPixelBufferIOSurfacePropertiesKey: [:], kCVPixelBufferMetalCompatibilityKey: true] as CFDictionary
        CVPixelBufferCreate(kCFAllocatorDefault, VideoWork.width, VideoWork.height,
                            kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange, attributes, &made)
        guard let pixels = made, let surface = CVPixelBufferGetIOSurface(pixels)?.takeUnretainedValue(),
              let picture = scene.makeTexture(width: 1600, height: 900) else { return nil }
        func plane(_ index: Int, _ format: MTLPixelFormat) -> MTLTexture? {
            let scale = index == 0 ? 1 : 2
            let desc = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: format, width: VideoWork.width / scale,
                                                                height: VideoWork.height / scale, mipmapped: false)
            desc.usage = .shaderWrite
            desc.storageMode = .shared
            return scene.device.makeTexture(descriptor: desc, iosurface: surface, plane: index)
        }
        guard let luma = plane(0, .r8Unorm), let chroma = plane(1, .rg8Unorm) else { return nil }
        return Frame(picture: picture, pixels: pixels, luma: luma, chroma: chroma)
    }

    // frame `number` of the clip, handed over once the gpu is done with it
    func draw(_ number: Int, done: @escaping (CVPixelBuffer, MTLTexture) -> Void) -> Bool {
        let frame = frames[number % frames.count]
        let time = Double(number) / 60
        guard let commands = queue.makeCommandBuffer(),
              scene.encode(into: frame.picture, time: time, angle: 0.72 + time * 0.5, commands: commands),
              let encoder = commands.makeComputeCommandEncoder() else { return false }
        encoder.setComputePipelineState(pipeline)
        encoder.setTexture(frame.picture, index: 0)
        encoder.setTexture(frame.luma, index: 1)
        encoder.setTexture(frame.chroma, index: 2)
        encoder.dispatchThreads(MTLSize(width: VideoWork.width / 2, height: VideoWork.height / 2, depth: 1),
                                threadsPerThreadgroup: MTLSize(width: 16, height: 16, depth: 1))
        encoder.endEncoding()
        commands.addCompletedHandler { _ in done(frame.pixels, frame.picture) }
        commands.commit()
        return true
    }

    // rgb to the brightness and color planes video uses
    private static let shader = """
    #include <metal_stdlib>
    using namespace metal;

    kernel void to_video(texture2d<float> picture [[texture(0)]],
                         texture2d<float, access::write> luma [[texture(1)]],
                         texture2d<float, access::write> chroma [[texture(2)]],
                         uint2 id [[thread_position_in_grid]]) {
        constexpr sampler smooth(filter::linear, address::clamp_to_edge);
        float2 size = float2(luma.get_width(), luma.get_height());
        float3 sum = 0;
        for (uint i = 0; i < 4; i++) {
            uint2 at = id * 2 + uint2(i & 1, i >> 1);
            float3 c = picture.sample(smooth, (float2(at) + 0.5) / size).rgb;
            sum += c * 0.25;
            luma.write(float4(0.0627 + 0.8588 * dot(c, float3(0.2126, 0.7152, 0.0722))), at);
        }
        float y = dot(sum, float3(0.2126, 0.7152, 0.0722));
        chroma.write(float4(0.502 + 0.8784 * float2((sum.b - y) / 1.8556, (sum.r - y) / 1.5748), 0, 0), id);
    }
    """
}

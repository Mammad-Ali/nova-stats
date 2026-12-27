import Foundation

struct BenchResult: Codable, Identifiable {
    var id: Date { date }
    var date = Date()
    var onBattery = false
    var cpuSingle: Double?
    var cpuMulti: Double?
    var render: Double? // the 3d chip drawn by the cpu, millions of rays a second
    var gpuTflops: Double?
    var sceneFps: Double? // the same chip in real time on the gpu
    var aiTflops: Double?
    var videoFps: Double?
    var memory: Double? // GB/s
    var ssdWrite: Double? // MB/s
    var ssdRead: Double?
    var spreads: [String: Double]? // how far the rounds were apart, ±
    var scale: Int? // 2 since the three-kernel cpu score; older cpu scores don't compare

    var currentScale: Bool { scale == 2 }
}

enum HistoryMetric: String, CaseIterable {
    case cpu, gpu, ai, video, memory, ssd

    var title: String {
        switch self {
        case .cpu: "CPU"
        case .gpu: "GPU"
        case .ai: "AI"
        case .video: "Video"
        case .memory: "RAM"
        case .ssd: "SSD"
        }
    }

    func value(_ run: BenchResult) -> Double? {
        switch self {
        case .cpu: run.currentScale ? run.cpuMulti : nil
        case .gpu: run.gpuTflops
        case .ai: run.aiTflops
        case .video: run.videoFps
        case .memory: run.memory
        case .ssd: run.ssdRead
        }
    }

    func format(_ v: Double) -> String {
        switch self {
        case .cpu: formatPoints(v)
        case .gpu, .ai: String(format: "%.2f TF", v)
        case .video: String(format: "%.0f fps", v)
        case .memory: String(format: "%.0f GB/s", v)
        case .ssd: formatRate(v * 1e6)
        }
    }
}

struct SessionReport: Codable, Identifiable {
    var id: Date { start }
    var game: String
    var start: Date
    var duration: TimeInterval
    var cpuAvg: Double
    var cpuPeak: Double
    var gpuAvg: Double
    var gpuPeak: Double
    var cpuTempAvg: Double?
    var cpuTempPeak: Double?
    var gpuTempAvg: Double?
    var gpuTempPeak: Double?
    var powerAvg: Double?
    var powerPeak: Double?
    var fpsAvg: Double?
    var fpsLow: Double? // 19 seconds out of 20 were faster than this
    var hotSeconds: Int
    var tempCurve: [Double] // cpu temperature over the session, about 120 points
}

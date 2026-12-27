import Foundation

// one look at the mac. the app takes them all the time, the widgets take
// their own while the app is closed
struct Reading: Codable {
    var date = Date()
    var cpu = 0.0
    var gpu = 0.0
    var memory = MemorySample()
    var disk = DiskSample()
    var net = NetSample()
    var temps = TempSample()
    var battery = BatterySample()
}

// a minute in the widgets' charts
struct Point: Codable {
    var date: Date
    var cpu = 0.0
    var cpuTemp: Double?
    var gpuTemp: Double?
    var down = 0.0
    var up = 0.0
    var battery: Double?
    var watts: Double?
}

extension Point {
    init(_ r: Reading) {
        self.init(date: r.date, cpu: r.cpu, cpuTemp: r.temps.cpu, gpuTemp: r.temps.gpu, down: r.net.down, up: r.net.up,
                  battery: r.battery.present ? r.battery.percent : nil, watts: r.battery.systemWatts)
    }
}

// what the app leaves for the widgets, once a minute
struct WidgetData: Codable {
    var reading = Reading()
    var minutes: [Point] = [] // since the app started, at most an hour
    var topApp: String?
    var topAppCPU = 0.0
    var fahrenheit = false
    var gameMode = false
    var overlay = false
    var testing = false // a benchmark or stress test is running
    var benchmarks: [BenchResult] = [] // the last few, newest first
    var session: SessionReport?

    // the widget runs in its own sandbox, so the file sits under the real
    // home folder, the one folder the widget is allowed to read
    static var file: URL {
        var home = NSHomeDirectory()
        if let entry = getpwuid(getuid()), let dir = entry.pointee.pw_dir {
            home = String(cString: dir)
        }
        return URL(fileURLWithPath: home).appendingPathComponent("Library/Application Support/Nova Stats/widgets.json")
    }

    static func load() -> WidgetData? {
        guard let data = try? Data(contentsOf: file) else { return nil }
        return try? JSONDecoder().decode(WidgetData.self, from: data)
    }

    func save() {
        guard let data = try? JSONEncoder().encode(self) else { return }
        try? FileManager.default.createDirectory(at: Self.file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? data.write(to: Self.file, options: .atomic)
    }
}

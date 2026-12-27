import AppKit
import WidgetKit

// everything a widget needs for one picture
struct Look {
    var reading: Reading
    var trail: [Point] // the last day, oldest first
    var app: WidgetData? // what only the app knows
    var appRuns = false

    var gameMode: Bool { appRuns && app?.gameMode == true }
    var overlay: Bool { gameMode && app?.overlay == true }
    var testing: Bool { appRuns && app?.testing == true }
}

// uses the app's numbers while it runs, and measures them itself while it doesn't
final class Probe {
    static let shared = Probe()

    private let lock = NSLock()
    private let cpu = CPUReader()
    private let gpu = GPUReader()
    private let memory = MemoryReader()
    private let disk = DiskReader()
    private let net = NetworkReader()
    private let battery = BatteryReader()
    private lazy var temps = TempReader()
    private var mine: (reading: Reading, time: TimeInterval)?

    var chip: String { cpu.name }

    func look() -> Look {
        lock.lock()
        defer { lock.unlock() }
        var app = WidgetData.load()
        TempUnit.fahrenheit = app?.fahrenheit ?? false
        let reading: Reading
        if let fresh = app?.reading, abs(fresh.date.timeIntervalSinceNow) < 90 {
            reading = fresh
        } else {
            battery.health = app?.reading.battery.health
            reading = measure()
            app?.topApp = nil // that was some time ago
        }
        return Look(reading: reading, trail: remember(reading, app?.minutes ?? []), app: app, appRuns: appRuns)
    }

    // only what the app is doing, for the buttons
    func state() -> Look {
        Look(reading: Reading(), trail: [], app: WidgetData.load(), appRuns: appRuns)
    }

    private var appRuns: Bool {
        // com.mammadali.novastats.widgets lives inside com.mammadali.novastats
        guard let id = Bundle.main.bundleIdentifier, let dot = id.lastIndex(of: ".") else { return false }
        return !NSRunningApplication.runningApplications(withBundleIdentifier: String(id[..<dot])).isEmpty
    }

    private func measure() -> Reading {
        let now = ProcessInfo.processInfo.systemUptime
        // all widgets ask at the same moment, one look is enough for them
        if let mine, now - mine.time < 5 { return mine.reading }

        // load and speeds are averages since the last look. after a long break
        // that says little, so take one fresh second instead
        if mine == nil || now - mine!.time > 900 {
            _ = cpu.read()
            _ = net.read()
            _ = disk.read(volumes: false)
            Thread.sleep(forTimeInterval: 1)
        }
        var r = Reading()
        r.cpu = cpu.read().total
        r.gpu = gpu.read().usage
        r.memory = memory.read()
        r.disk = disk.read(volumes: false)
        r.net = net.read()
        temps.read(into: &r.temps, everything: true, list: false)
        battery.readBattery(into: &r.battery)
        battery.readPower(into: &r.battery)
        mine = (r, ProcessInfo.processInfo.systemUptime)
        return r
    }

    // the widgets keep a day of their own, so the charts aren't empty after
    // the app starts, and go on while it's closed
    private func remember(_ reading: Reading, _ minutes: [Point]) -> [Point] {
        let d = UserDefaults.standard
        let saved = d.data(forKey: "trail").flatMap { try? JSONDecoder().decode([Point].self, from: $0) } ?? []

        // a point a minute for the last hour, one every ten minutes before that
        var kept: [Int: Point] = [:]
        for point in saved + minutes + [Point(reading)] {
            let age = Date().timeIntervalSince(point.date)
            guard age < 86_400, age > -60 else { continue }
            let minute = Int(point.date.timeIntervalSince1970 / 60)
            let slot = age < 3900 ? minute : minute / 10 * 10
            if let known = kept[slot], known.battery != nil || point.battery == nil { continue }
            kept[slot] = point
        }
        let trail = kept.values.sorted { $0.date < $1.date }
        d.set(try? JSONEncoder().encode(trail), forKey: "trail")
        return trail
    }
}

struct Entry: TimelineEntry {
    let date: Date
    let look: Look

    // minutes since the numbers were taken
    var age: Int { max(Int(date.timeIntervalSince(look.reading.date) / 60), 0) }

    func chart(_ hours: Double) -> Double { chartHours(look.trail, upTo: hours, end: date) }
}

struct Provider: TimelineProvider {
    func placeholder(in context: Context) -> Entry {
        Entry(date: .now, look: .sample)
    }

    func getSnapshot(in context: Context, completion: @escaping (Entry) -> Void) {
        completion(Entry(date: .now, look: context.isPreview ? .sample : Probe.shared.look()))
    }

    // macOS decides when it asks again, so the same numbers go in a few more
    // times: later pictures say how old they are
    func getTimeline(in context: Context, completion: @escaping (Timeline<Entry>) -> Void) {
        let look = Probe.shared.look()
        let now = Date()
        let entries = [0, 15, 30, 45, 60, 120, 240].map { Entry(date: now.addingTimeInterval($0 * 60), look: look) }
        completion(Timeline(entries: entries, policy: .after(now.addingTimeInterval(300))))
    }
}

// what the widget gallery shows
extension Look {
    static let sample: Look = {
        var r = Reading()
        r.cpu = 0.23
        r.gpu = 0.12
        r.memory.total = 17.18e9
        r.memory.used = 9.6e9
        r.disk.total = 494e9
        r.disk.free = 300e9
        r.net.down = 1.2e6
        r.net.up = 84e3
        r.net.totalDown = 38.4e9
        r.net.totalUp = 4.1e9
        r.temps.cpu = 48
        r.temps.gpu = 44
        r.temps.ssd = 36
        r.temps.battery = 31
        r.temps.performanceCores = (0..<16).map { 46 + Double($0 * 7 % 13) }
        r.temps.efficiencyCores = (0..<6).map { 42 + Double($0 * 5 % 7) }
        r.temps.gpuCores = (0..<18).map { 40 + Double($0 * 7 % 11) }
        r.battery.present = true
        r.battery.percent = 0.76
        r.battery.minutesLeft = 372
        r.battery.health = 1
        r.battery.cycles = 66
        r.battery.systemWatts = 6.2

        let trail = (0..<204).map { i -> Point in
            let ago = Double(i < 144 ? 1500 - i * 10 : 203 - i) // minutes: ten apart, then one
            let quick = sin(ago / 5), slow = sin(ago / 21)
            var p = Point(date: Date().addingTimeInterval(-ago * 60))
            p.cpu = 0.16 + 0.08 * quick + (i % 9 == 0 ? 0.25 : 0)
            p.cpuTemp = 47 + 6 * slow
            p.gpuTemp = 43 + 5 * slow
            p.down = 1.1e6 + 0.8e6 * quick
            p.up = 90e3 + 40e3 * quick
            // charged in the evening, on battery since the morning
            p.battery = ago > 1100 ? 1 - (ago - 1100) / 700 : min(1, 0.76 + ago / 2100)
            p.watts = 7 + 3 * slow
            return p
        }

        var app = WidgetData()
        app.topApp = "Safari"
        app.topAppCPU = 0.06
        var bench = BenchResult()
        bench.scale = 2
        bench.cpuSingle = 3012
        bench.cpuMulti = 17_940
        bench.gpuTflops = 4.12
        bench.aiTflops = 2.61
        bench.videoFps = 214
        bench.memory = 137
        bench.ssdRead = 6410
        app.benchmarks = [bench]
        let warmUp = (0..<120).map { i -> Double in
            let t = Double(i)
            return 78 - 26 * exp(-t / 18) + 3 * sin(t / 4)
        }
        app.session = SessionReport(game: "Your game", start: Date().addingTimeInterval(-7200), duration: 4320,
                                    cpuAvg: 0.41, cpuPeak: 0.83, gpuAvg: 0.88, gpuPeak: 0.99, cpuTempPeak: 84,
                                    fpsAvg: 58, fpsLow: 47, hotSeconds: 0,
                                    tempCurve: warmUp)
        return Look(reading: r, trail: trail, app: app)
    }()
}

import Foundation

struct AppUsage: Identifiable {
    let id: String
    let name: String
    let path: String?
    var cpu = 0.0     // share of the whole cpu, 0...1
    var memory = 0.0  // bytes, same number Activity Monitor shows
    var gpu = 0.0     // share of the graphics chip's time, 0...1
    var watts = 0.0   // its work on the cpu plus its part of what the gpu uses
}

// groups processes by the app they belong to, so Chrome and all of its
// helpers show up as one "Google Chrome"
final class ProcessReader {
    // apple silicon counts energy and gpu time per process, intel macs don't
    static let countsPower = sysctlInt("hw.optional.arm64") == 1

    private var lastTimes: [pid_t: UInt64] = [:]
    private var lastEnergy: [pid_t: UInt64] = [:]
    private var lastSample: UInt64 = 0
    private var calm: [String: AppUsage] = [:]
    private lazy var gpuApps = GPUApps()
    private var names: [pid_t: (key: String, name: String, path: String?)] = [:]
    private let tick: Double
    private let cores = Double(ProcessInfo.processInfo.activeProcessorCount)

    init() {
        var timebase = mach_timebase_info()
        mach_timebase_info(&timebase)
        tick = Double(timebase.numer) / Double(timebase.denom)
    }

    func read() -> [AppUsage] {
        let count = proc_listallpids(nil, 0)
        guard count > 0 else { return [] }
        var pids = [pid_t](repeating: 0, count: Int(count) + 64)
        let found = Int(proc_listallpids(&pids, Int32(pids.count * MemoryLayout<pid_t>.size)))

        let now = mach_absolute_time()
        let elapsed = lastSample > 0 ? Double(now &- lastSample) * tick / 1e9 : 0 // seconds
        let gpu = Self.countsPower ? gpuApps.read() : GPUApps.Use()
        let gpuTime = gpu.time.values.reduce(0, +)
        var groups: [String: AppUsage] = [:]
        var times: [pid_t: UInt64] = [:]
        var energy: [pid_t: UInt64] = [:]

        for pid in Set(pids.prefix(found)).union(gpu.time.keys) where pid > 0 {
            var one = AppUsage(id: "", name: "", path: nil)
            var usage = rusage_info_v6()
            let ok = withUnsafeMutablePointer(to: &usage) {
                $0.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) {
                    proc_pid_rusage(pid, RUSAGE_INFO_V6, $0)
                }
            }
            if ok == 0 {
                // these are mach ticks on apple silicon, not nanoseconds
                let total = usage.ri_user_time + usage.ri_system_time
                times[pid] = total
                energy[pid] = usage.ri_energy_nj
                one.memory = Double(usage.ri_phys_footprint)
                if elapsed > 0, let before = lastTimes[pid], total >= before {
                    one.cpu = Double(total - before) * tick / 1e9 / elapsed / cores
                }
                if elapsed > 0, let before = lastEnergy[pid], usage.ri_energy_nj >= before {
                    one.watts = Double(usage.ri_energy_nj - before) / 1e9 / elapsed
                }
            }
            if elapsed > 0, let time = gpu.time[pid] {
                one.gpu = time / elapsed
                one.watts += gpu.joules / elapsed * time / gpuTime
            }
            // other users' processes only show up if they draw something
            guard ok == 0 || one.gpu > 0 else { continue }

            let who = identity(pid)
            var app = groups[who.key] ?? AppUsage(id: who.key, name: who.name, path: who.path)
            app.cpu += one.cpu
            app.memory += one.memory
            app.gpu += one.gpu
            app.watts += one.watts
            groups[who.key] = app
        }

        lastTimes = times
        lastEnergy = energy
        lastSample = now
        names = names.filter { times[$0.key] != nil || gpu.time[$0.key] != nil }

        // read every second these jump around, so the last second counts too
        if elapsed < 1.5 {
            for (id, before) in calm {
                guard var app = groups[id] else { continue }
                app.cpu = (app.cpu + before.cpu) / 2
                app.gpu = (app.gpu + before.gpu) / 2
                app.watts = (app.watts + before.watts) / 2
                groups[id] = app
            }
        }
        calm = groups
        return Array(groups.values)
    }

    func identity(_ pid: pid_t) -> (key: String, name: String, path: String?) {
        if let known = names[pid] { return known }

        var buf = [CChar](repeating: 0, count: 4096)
        let path = proc_pidpath(pid, &buf, UInt32(buf.count)) > 0 ? cString(buf) : ""
        let result: (String, String, String?)
        if let range = path.range(of: ".app/") {
            // the first .app in the path is the app the user knows
            let app = String(path[..<range.lowerBound]) + ".app"
            var name = FileManager.default.displayName(atPath: app)
            if name.hasSuffix(".app") { name.removeLast(4) }
            result = (app, name, app)
        } else {
            var short = [CChar](repeating: 0, count: 256)
            proc_name(pid, &short, UInt32(short.count))
            let name = cString(short).isEmpty ? (path as NSString).lastPathComponent : cString(short)
            result = ("proc:" + name, name, nil)
        }
        names[pid] = result
        return result
    }
}

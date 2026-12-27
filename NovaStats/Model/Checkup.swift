import AppKit
import Observation

// "why is my mac slow?": watches the mac for a few seconds, then says in plain
// words what holds it back
@Observable
final class Checkup {
    static let shared = Checkup()
    static let length = 5.0

    private(set) var running = false
    private(set) var findings: [Finding] = []
    private(set) var restarted: Date?

    enum Part: CaseIterable, Identifiable {
        case heat, memory, apps, disk, battery

        var id: Self { self }

        var title: String {
            switch self {
            case .heat: "Heat"
            case .memory: "Memory"
            case .apps: "Apps"
            case .disk: "Disk space"
            case .battery: "Low Power Mode"
            }
        }

        var icon: String {
            switch self {
            case .heat: "thermometer.medium"
            case .memory: "memorychip"
            case .apps: "square.stack"
            case .disk: "internaldrive"
            case .battery: "battery.25percent"
            }
        }
    }

    struct Finding: Identifiable {
        enum Weight { case fine, watch, slows }

        let id = UUID()
        var part: Part
        var weight = Weight.fine
        var blame = "" // "Heat" in "Heat slows your Mac down."
        var title = ""
        var text: String
        var list = "" // what the apps below have in common
        var apps: [Culprit] = []
        var fix: Fix?

        var full: String { apps.isEmpty ? text : "\(text) \(list):" }
    }

    struct Culprit {
        var name: String
        var path: String?
        var value: String
    }

    // everything the verdict is made of
    struct Facts {
        var thermal = ProcessInfo.ThermalState.nominal
        var temperature: Double?
        var memory = MemorySample()
        var swappedIn = 0.0 // bytes a second coming back from the disk
        var cpu = 0.0
        var gpu = 0.0
        var cores = ProcessInfo.processInfo.activeProcessorCount
        var apps: [AppUsage] = []
        var disk = DiskSample()
        var lowPower = false
        var testing = false

        // macOS's helpers under one name each, "Spotlight" instead of five processes
        var workers: [Worker] {
            var all: [String: Worker] = [:]
            for app in apps {
                let job = MacJob.of(app.name)
                let id = job.map { "\($0)" } ?? app.id
                var worker = all[id] ?? Worker(name: job?.name ?? app.name, path: job == nil ? app.path : nil, job: job)
                worker.cpu += app.cpu
                worker.memory += app.memory
                worker.gpu += app.gpu
                all[id] = worker
            }
            return Array(all.values)
        }
    }

    struct Worker {
        var name: String
        var path: String?
        var job: MacJob?
        var cpu = 0.0
        var memory = 0.0
        var gpu = 0.0
    }

    var slows: [Finding] { findings.filter { $0.weight == .slows } }
    var watch: [Finding] { findings.filter { $0.weight == .watch } }
    var fine: [Finding] { findings.filter { $0.weight == .fine } }

    var verdict: String {
        switch slows.count {
        case 0: "Nothing slows your Mac down."
        case 1: "\(slows[0].blame) slows your Mac down."
        default: "\(slows.count) things slow your Mac down."
        }
    }

    // for when it's all fine but doesn't feel that way
    var advice: String {
        let days = restarted.map { Int(Date().timeIntervalSince($0) / 86400) } ?? 0
        let first = days >= 7 ? "If it still feels slow, restart it. The last restart was \(days) days ago."
            : "If it feels slow from time to time, run this check while it happens."
        return first + " If only websites are slow, it's the internet, not your Mac."
    }

    // the same in one go, for siri and shortcuts
    var summary: String {
        let found = (slows + watch).map { finding in
            let names = finding.apps.map(\.name).formatted(.list(type: .and).locale(Locale(identifier: "en_US")))
            return "\(finding.title). \(finding.full)" + (names.isEmpty ? "" : " \(names).")
        }
        return ([verdict] + (found.isEmpty ? [advice] : found)).joined(separator: " ")
    }

    @MainActor
    func run() async {
        guard !running else {
            while running { try? await Task.sleep(for: .milliseconds(100)) }
            return
        }
        running = true
        findings = []
        restarted = bootDate()
        let m = await Monitor.shared.ready()
        var facts = Facts()
        facts.testing = TestLab.shared.running
        async let watched = Self.watch()

        // these are known right away, apps and memory need the few seconds
        try? await Task.sleep(for: .milliseconds(600))
        facts.thermal = ProcessInfo.processInfo.thermalState
        facts.temperature = m.temps.cpu
        findings.append(Self.heat(facts))
        try? await Task.sleep(for: .milliseconds(500))
        facts.disk = m.disk
        findings.append(Self.disk(facts))
        try? await Task.sleep(for: .milliseconds(500))
        facts.lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
        findings.append(Self.battery(facts))

        let seen = await watched
        facts.apps = seen.apps
        facts.cpu = seen.cpu
        facts.swappedIn = seen.swappedIn
        facts.gpu = ProcessReader.countsPower ? min(seen.apps.reduce(0) { $0 + $1.gpu }, 1) : m.gpu.usage
        facts.memory = m.memory
        findings = Self.judge(facts)
        running = false
    }

    // only for looking at the panel with made up numbers
    func show(_ facts: Facts, restarted: Date?) {
        self.restarted = restarted
        findings = Self.judge(facts)
    }

    static func judge(_ f: Facts) -> [Finding] {
        [heat(f), memory(f)] + apps(f) + [disk(f), battery(f)]
    }

    private static func heat(_ f: Facts) -> Finding {
        let chip = f.temperature.map { "The chip is at \(formatTempWithUnit($0))" } ?? "The chip is hot"
        switch f.thermal {
        case .critical:
            return Finding(part: .heat, weight: .slows, blame: "Heat", title: "Your Mac is far too hot",
                           text: "\(chip), so macOS slows it down a lot to protect it. Stop heavy apps and let it cool down on a hard, flat surface.",
                           fix: .temperatures)
        case .serious:
            return Finding(part: .heat, weight: .slows, blame: "Heat", title: "Your Mac is hot",
                           text: "\(chip), so macOS runs it slower until it cools down. Quit heavy apps and keep the Mac on a hard, flat surface.",
                           fix: .temperatures)
        case .fair:
            return Finding(part: .heat, weight: .watch, title: "Your Mac is getting hot",
                           text: "\(chip). If it gets hotter, macOS will slow it down.", fix: .temperatures)
        default:
            return Finding(part: .heat, text: f.temperature.map { "\(formatTempWithUnit($0)), macOS lets the chip run at full speed" } ?? "No problem")
        }
    }

    private static func memory(_ f: Facts) -> Finding {
        let m = f.memory
        let biggest = f.workers.filter { $0.memory > 200e6 }.sorted { $0.memory > $1.memory }.prefix(3)
            .map { Culprit(name: $0.name, path: $0.path, value: formatMemory($0.memory)) }
        if m.pressure >= 2 {
            return Finding(part: .memory, weight: .slows, blame: "Too little memory",
                           title: m.pressure >= 4 ? "Memory is full" : "Memory is almost full",
                           text: "Your apps need more than the \(formatMemory(m.total)) this Mac has, so macOS keeps moving data to the disk and back. Quit apps you don't need.",
                           list: "These are the biggest", apps: biggest, fix: .memoryApps)
        }
        if f.swappedIn > 30e6 {
            return Finding(part: .memory, weight: .slows, blame: "Too little memory", title: "Apps wait for the disk",
                           text: "They had to leave memory to make room, and macOS is bringing them back now. It passes soon, and fewer open apps help.",
                           list: "These are the biggest", apps: biggest, fix: .memoryApps)
        }
        if m.total > 0, m.swap > m.total / 4 {
            return Finding(part: .memory, weight: .watch, title: "Some apps don't fit into memory",
                           text: "\(formatMemory(m.swap)) had to move to the disk. Going back to an app you haven't used for a while can take a moment.",
                           list: "These are the biggest", apps: biggest, fix: .memoryApps)
        }
        return Finding(part: .memory, text: "\(formatMemory(m.used)) of \(formatMemory(m.total)) in use, that's enough")
    }

    private static func apps(_ f: Facts) -> [Finding] {
        if f.testing {
            return [Finding(part: .apps, weight: .slows, blame: "The test", title: "Nova Stats is running a test",
                            text: "It keeps the chip busy on purpose. Stop it and your Mac is back at full speed.", fix: .stopTest)]
        }
        var found: [Finding] = []
        let busy = f.workers.filter { $0.cpu > 0.02 }.sorted { $0.cpu > $1.cpu }
        let heavy = max(1.5 / Double(f.cores), 0.15) // one and a half cores
        if f.cpu >= 0.8 {
            let alone = busy.first.flatMap { $0.cpu > f.cpu * 0.6 ? $0.name : nil }
            found.append(Finding(part: .apps, weight: .slows, blame: alone ?? "A busy processor", title: "The processor is at its limit",
                                 text: "\(formatPercent(f.cpu)) of it is in use, so everything has to wait. Quit what you don't need.",
                                 list: "These work the hardest",
                                 apps: busy.prefix(3).map { Culprit(name: $0.name, path: $0.path, value: formatShare($0.cpu)) }, fix: .cpuApps))
        } else if let first = busy.first, first.cpu >= heavy {
            if let job = first.job {
                found.append(Finding(part: .apps, weight: .watch, title: "\(job.name) \(job.doing)",
                                     text: "That takes \(formatShare(first.cpu)) of the processor right now. It's part of macOS and stops by itself."))
            } else {
                found.append(Finding(part: .apps, weight: .watch, title: "\(first.name) works hard",
                                     text: "It takes \(formatShare(first.cpu)) of the processor. If you aren't waiting for it to finish something, quit it and open it again.",
                                     fix: .cpuApps))
            }
        }
        if f.gpu >= 0.85 {
            let drawing = f.workers.filter { $0.gpu > 0.03 }.sorted { $0.gpu > $1.gpu }.prefix(3)
            found.append(Finding(part: .apps, weight: .slows, blame: "A busy graphics chip", title: "The graphics chip is at its limit",
                                 text: "Games, videos and animations can stutter. In games, a lower picture quality helps.",
                                 list: "These use it the most",
                                 apps: drawing.map { Culprit(name: $0.name, path: $0.path, value: formatShare(min($0.gpu, 1))) }, fix: .gpuApps))
        }
        if found.isEmpty {
            found.append(Finding(part: .apps, text: busy.first.map { "\($0.name) uses the most, only \(formatShare($0.cpu)) of the processor" } ?? "None of them works hard"))
        }
        return found
    }

    private static func disk(_ f: Facts) -> Finding {
        let free = f.disk.free
        guard f.disk.total > 0 else { return Finding(part: .disk, text: "No problem") }
        if free < 10e9 {
            return Finding(part: .disk, weight: .slows, blame: "A full disk", title: "The disk is almost full",
                           text: "Only \(formatBytes(free)) is free. macOS needs free space to work, and without it apps freeze. Try to free up 20 GB.",
                           fix: .storage)
        }
        if free < 25e9 {
            return Finding(part: .disk, weight: .watch, title: "The disk is getting full",
                           text: "\(formatBytes(free)) is free. With less than 10 GB your Mac gets slow.", fix: .storage)
        }
        return Finding(part: .disk, text: "\(formatBytes(free)) free, that's enough")
    }

    private static func battery(_ f: Facts) -> Finding {
        guard f.lowPower else { return Finding(part: .battery, text: "Off, so nothing holds the chip back") }
        return Finding(part: .battery, weight: .slows, blame: "Low Power Mode", title: "Low Power Mode is on",
                       text: "macOS runs the chip slower to save the battery. Turn it off when you need full speed.", fix: .batterySettings)
    }

    private struct Seen: Sendable {
        var apps: [AppUsage]
        var cpu: Double
        var swappedIn: Double
    }

    // looks twice, a few seconds apart
    private static func watch() async -> Seen {
        let cpu = CPUReader(), processes = ProcessReader()
        _ = cpu.read()
        _ = processes.read()
        let times = cpuTimes(), pages = swappedInPages(), start = ProcessInfo.processInfo.systemUptime
        try? await Task.sleep(for: .seconds(length))

        let elapsed = ProcessInfo.processInfo.systemUptime - start
        let load = cpu.read().total
        let mine = ProcessInfo.processInfo.processIdentifier
        var apps = Dictionary(processes.read().map { ($0.id, $0) }) { a, _ in a }
        for id in apps.keys { apps[id]?.cpu = 0 }
        for (pid, seconds) in cpuTimes() where pid != mine {
            guard let before = times[pid], seconds > before else { continue }
            let who = processes.identity(pid)
            apps[who.key, default: AppUsage(id: who.key, name: who.name, path: who.path)].cpu
                += (seconds - before) / elapsed / Double(ProcessInfo.processInfo.activeProcessorCount)
        }
        apps[processes.identity(mine).key] = nil // looking at it costs something too
        let back = Double(swappedInPages() &- pages) * Double(vm_kernel_page_size) / elapsed
        return Seen(apps: Array(apps.values), cpu: load, swappedIn: back)
    }

    // cpu seconds of every process. apps can't ask about macOS's own ones, ps can
    private static func cpuTimes() -> [pid_t: Double] {
        let ps = Process(), out = Pipe()
        ps.executableURL = URL(fileURLWithPath: "/bin/ps")
        ps.arguments = ["-Axo", "pid=,time="]
        ps.environment = ["LC_ALL": "C"]
        ps.standardOutput = out
        guard (try? ps.run()) != nil else { return [:] }
        let text = String(decoding: out.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        ps.waitUntilExit()
        var times: [pid_t: Double] = [:]
        for line in text.split(separator: "\n") {
            let parts = line.split(separator: " ")
            guard parts.count == 2, let pid = pid_t(parts[0]) else { continue }
            times[pid] = parts[1].split(separator: ":").reduce(0) { $0 * 60 + (Double($1) ?? 0) } // 825:22.13
        }
        return times
    }

    private static func swappedInPages() -> UInt64 {
        var stats = vm_statistics64()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64_data_t>.stride / MemoryLayout<integer_t>.stride)
        let ok = withUnsafeMutablePointer(to: &stats) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics64(mach_host_self(), HOST_VM_INFO64, $0, &count)
            }
        }
        return ok == KERN_SUCCESS ? stats.swapins : 0
    }
}

// where a finding can be fixed
enum Fix {
    case temperatures, memoryApps, cpuApps, gpuApps, storage, batterySettings, stopTest

    var title: String {
        switch self {
        case .temperatures: "Show temperatures"
        case .memoryApps, .cpuApps, .gpuApps: "Show apps"
        case .storage: "See what takes space"
        case .batterySettings: "Open battery settings"
        case .stopTest: "Stop the test"
        }
    }

    func open() {
        let defaults = UserDefaults.standard
        switch self {
        case .temperatures: go(.sensors)
        case .memoryApps:
            defaults.set(AppSort.memory.rawValue, forKey: "appSort")
            go(.memory)
        case .cpuApps:
            defaults.set(AppSort.cpu.rawValue, forKey: "appSort")
            go(.memory)
        case .gpuApps: go(.gpu)
        case .storage:
            defaults.set("storage", forKey: "diskPanel")
            go(.disk)
        case .batterySettings:
            NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.Battery-Settings.extension")!)
        case .stopTest:
            TestLab.shared.stop()
            Windows.shared.closeCheckup()
        }
    }

    private func go(_ tab: Tab) {
        UIState.shared.tab = tab
        Windows.shared.closeCheckup()
    }
}

// what macOS's own helpers are up to, in words people know
enum MacJob: CaseIterable {
    case search, backup, photos, updates, safety, cloud, windows, system

    static func of(_ process: String) -> MacJob? {
        allCases.first { $0.processes.contains(process) }
    }

    private var processes: [String] {
        switch self {
        case .search: ["mds", "mds_stores", "mdworker", "mdworker_shared", "mdbulkimport", "corespotlightd"]
        case .backup: ["backupd", "backupd-helper"]
        case .photos: ["photoanalysisd", "mediaanalysisd", "photolibraryd"]
        case .updates: ["softwareupdated", "mobileassetd", "installd", "system_installd", "UpdateBrainService", "appstored"]
        case .safety: ["XprotectService", "XProtect", "syspolicyd", "trustd"]
        case .cloud: ["cloudd", "bird", "fileproviderd"]
        case .windows: ["WindowServer"]
        case .system: ["kernel_task", "launchd"]
        }
    }

    var name: String {
        switch self {
        case .search: "Spotlight"
        case .backup: "Time Machine"
        case .photos: "Photos"
        case .updates: "Software Update"
        case .cloud: "iCloud"
        case .safety, .windows, .system: "macOS"
        }
    }

    var doing: String {
        switch self {
        case .search: "is indexing your files"
        case .backup: "is making a backup"
        case .photos: "is looking through your pictures"
        case .updates: "is getting an update ready"
        case .safety: "is checking apps for malware"
        case .cloud: "is syncing your files"
        case .windows: "is busy drawing windows"
        case .system: "is busy"
        }
    }
}

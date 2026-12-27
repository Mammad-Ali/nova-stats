import SwiftUI
import WidgetKit

// opens the matching tab in the app
func link(_ place: String) -> URL { URL(string: "novastats://" + place)! }

// MARK: small, a ring and a line of text

struct RingView<Corner: View>: View {
    var entry: Entry
    var icon: String
    var title: String
    var value: Double
    var color: Color = Nova.sun
    var footer: String
    var tab: String
    @ViewBuilder var corner: Corner

    var body: some View {
        VStack(spacing: 0) {
            WidgetTitle(icon: icon, title: title) { corner }
            Spacer(minLength: 4)
            WidgetRing(value: value, color: color)
                .padding(.bottom, -8) // the ring is open at the bottom
            Spacer(minLength: 0)
            Footer(entry: entry, text: footer)
        }
        .widgetURL(link(tab))
    }
}

struct CPUView: View {
    var entry: Entry

    var body: some View {
        let r = entry.look.reading
        // which app is busiest is something only the app knows
        let app = entry.look.app.flatMap { data in data.topApp.map { "\($0) \(formatShare(data.topAppCPU))" } }
        RingView(entry: entry, icon: "cpu", title: "CPU", value: r.cpu, footer: app ?? Probe.shared.chip, tab: "cpu") {
            TempText(value: r.temps.cpu)
        }
    }
}

struct MemoryView: View {
    var entry: Entry

    var body: some View {
        let m = entry.look.reading.memory
        RingView(entry: entry, icon: "memorychip", title: "Memory", value: m.fraction,
                 footer: "\(formatMemory(m.used)) of \(formatMemory(m.total))", tab: "memory") {
            Circle()
                .fill(m.pressure >= 4 ? Nova.red : m.pressure >= 2 ? Nova.amber : Nova.green)
                .frame(width: 7, height: 7)
        }
    }
}

struct StorageView: View {
    var entry: Entry

    var body: some View {
        let d = entry.look.reading.disk
        RingView(entry: entry, icon: "internaldrive", title: "Storage", value: d.fraction,
                 footer: "\(formatBytes(d.free)) free", tab: "disk") {
            TempText(value: entry.look.reading.temps.ssd)
        }
    }
}

// MARK: battery

extension BatterySample {
    var ringColor: Color { percent <= 0.2 && !pluggedIn ? Nova.red : Nova.sun }

    var state: String {
        if full { return "Charged" }
        if charging { return minutesLeft.map { "Full in \(formatMinutes($0))" } ?? "Charging" }
        if pluggedIn { return "Plugged in" }
        return minutesLeft.map { "\(formatMinutes($0)) left" } ?? "On battery"
    }
}

struct BatteryView: View {
    var entry: Entry

    var body: some View {
        let b = entry.look.reading.battery
        if b.present {
            RingView(entry: entry, icon: b.pluggedIn ? "bolt.fill" : "battery.75percent", title: "Battery",
                     value: b.percent, color: b.ringColor, footer: b.state, tab: "battery") {
                Watts(value: b.systemWatts, size: 12)
            }
        } else {
            VStack(spacing: 6) {
                WidgetTitle(icon: "bolt.fill", title: "Power")
                Spacer(minLength: 0)
                Watts(value: b.systemWatts, size: 30)
                Spacer(minLength: 0)
                Footer(entry: entry, text: "The whole Mac")
            }
            .widgetURL(link("battery"))
        }
    }
}

struct Watts: View {
    var value: Double?
    var size: CGFloat

    var body: some View {
        Text(value.map(formatWatts) ?? "—")
            .font(.system(size: size, weight: .semibold).monospacedDigit())
            .foregroundStyle(Nova.textHi)
    }
}

struct BatteryWideView: View {
    var entry: Entry

    var body: some View {
        let b = entry.look.reading.battery
        HStack(spacing: 16) {
            if b.present {
                WidgetRing(value: b.percent, color: b.ringColor, size: 108, width: 10, font: 27)
            } else {
                Watts(value: b.systemWatts, size: 30)
                    .frame(width: 108)
            }
            VStack(alignment: .leading, spacing: 8) {
                WidgetTitle(icon: b.pluggedIn || !b.present ? "bolt.fill" : "battery.75percent",
                            title: b.present ? b.state : "The whole Mac") {
                    Footer(entry: entry, text: chartLength(entry.chart(24)))
                }
                if b.present {
                    TrailChart(points: entry.look.trail, end: entry.date, hours: 24, top: 1,
                               lines: [TrailLine(color: b.ringColor) { $0.battery }])
                    HStack(spacing: 8) {
                        SmallStat(label: "Whole Mac", value: b.systemWatts.map(formatWatts) ?? "—")
                        SmallStat(label: "Health", value: b.health.map(formatPercent) ?? "—")
                        SmallStat(label: "Cycles", value: "\(b.cycles)")
                    }
                } else {
                    TrailChart(points: entry.look.trail, end: entry.date, hours: 24, least: 10,
                               lines: [TrailLine(color: Nova.sun) { $0.watts }])
                }
            }
        }
        .widgetURL(link("battery"))
    }
}

// MARK: temperatures

struct TempView: View {
    var entry: Entry

    var body: some View {
        let t = entry.look.reading.temps
        VStack(alignment: .leading, spacing: 8) {
            WidgetTitle(icon: "thermometer.medium", title: "Temperatures")
            row("CPU", t.cpu)
            row("GPU", t.gpu)
            row("SSD", t.ssd)
            if t.battery != nil { row("Battery", t.battery) }
            Spacer(minLength: 0)
            Footer(entry: entry, text: "Hottest core \(formatTemp(t.cpuHottest ?? t.cpu))")
        }
        .widgetURL(link("sensors"))
    }

    private func row(_ name: String, _ value: Double?) -> some View {
        HStack(spacing: 8) {
            Text(name)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(Nova.textMid)
                .frame(width: 42, alignment: .leading)
            Meter(value: (value ?? 0) / 110, color: Nova.heat(value), height: 4)
            TempText(value: value, size: 11)
                .frame(width: 30, alignment: .trailing)
        }
    }
}

struct TempWideView: View {
    var entry: Entry

    var body: some View {
        let t = entry.look.reading.temps
        HStack(spacing: 14) {
            ChipMap(performance: t.performanceCores, efficiency: t.efficiencyCores, gpu: t.gpuCores)
                .scaleEffect(0.5)
                .frame(width: 150, height: 108)
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 6) {
                    SmallStat(label: "CPU", value: formatTemp(t.cpu), color: Nova.heat(t.cpu), dot: Nova.sun)
                    SmallStat(label: "GPU", value: formatTemp(t.gpu), color: Nova.heat(t.gpu), dot: Nova.up)
                    SmallStat(label: "SSD", value: formatTemp(t.ssd), color: Nova.heat(t.ssd))
                }
                TrailChart(points: entry.look.trail, end: entry.date, hours: 3, top: 100, bottom: 20,
                           lines: [TrailLine(color: Nova.up) { $0.gpuTemp }, TrailLine(color: Nova.sun) { $0.cpuTemp }])
                Footer(entry: entry, text: "The last \(chartLength(entry.chart(3)))")
            }
        }
        .widgetURL(link("sensors"))
    }
}

// MARK: network

struct NetworkView: View {
    var entry: Entry

    var body: some View {
        let n = entry.look.reading.net
        VStack(alignment: .leading, spacing: 7) {
            WidgetTitle(icon: "network", title: "Network")
            InfoRow(icon: "arrow.down", color: Nova.down, text: formatRate(n.down), size: 14)
            InfoRow(icon: "arrow.up", color: Nova.up, text: formatRate(n.up), size: 14)
            NetworkChart(entry: entry)
            Footer(entry: entry, text: "\(formatBytes(n.totalDown + n.totalUp)) since start-up")
        }
        .widgetURL(link("network"))
    }
}

struct NetworkWideView: View {
    var entry: Entry

    var body: some View {
        let n = entry.look.reading.net
        HStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 8) {
                WidgetTitle(icon: "network", title: "Network")
                Spacer(minLength: 0)
                InfoRow(icon: "arrow.down", color: Nova.down, text: formatRate(n.down), size: 16)
                InfoRow(icon: "arrow.up", color: Nova.up, text: formatRate(n.up), size: 16)
                Spacer(minLength: 0)
                Footer(entry: entry, text: "The last hour")
            }
            .frame(width: 116)
            VStack(spacing: 8) {
                NetworkChart(entry: entry)
                HStack(spacing: 8) {
                    SmallStat(label: "Received", value: formatBytes(n.totalDown))
                    SmallStat(label: "Sent", value: formatBytes(n.totalUp))
                }
            }
        }
        .widgetURL(link("network"))
    }
}

struct NetworkChart: View {
    var entry: Entry

    var body: some View {
        TrailChart(points: entry.look.trail, end: entry.date, hours: 1, least: 50_000,
                   lines: [TrailLine(color: Nova.down) { $0.down }, TrailLine(color: Nova.up) { $0.up }])
    }
}

// MARK: everything at once

struct RingColumn: View {
    var title: String
    var value: Double
    var temp: Double?
    var size: CGFloat

    var body: some View {
        VStack(spacing: 6) {
            WidgetRing(value: value, size: size, width: 7, font: 17)
            HStack(spacing: 4) {
                Text(title)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Nova.textMid)
                if temp != nil { TempText(value: temp, size: 11) }
            }
        }
    }
}

struct SystemView: View {
    var entry: Entry

    var body: some View {
        let r = entry.look.reading
        HStack(spacing: 12) {
            RingColumn(title: "CPU", value: r.cpu, temp: r.temps.cpu, size: 64)
            RingColumn(title: "GPU", value: r.gpu, temp: r.temps.gpu, size: 64)
            RingColumn(title: "RAM", value: r.memory.fraction, size: 64)
            VStack(alignment: .leading, spacing: 9) {
                InfoRow(icon: "arrow.down", color: Nova.down, text: formatRate(r.net.down))
                InfoRow(icon: "arrow.up", color: Nova.up, text: formatRate(r.net.up))
                InfoRow(icon: "internaldrive", text: formatBytes(r.disk.free))
                if entry.age >= 15 {
                    InfoRow(icon: "clock", text: ago(entry.age))
                } else {
                    InfoRow(icon: "bolt.fill", text: r.battery.systemWatts.map(formatWatts) ?? "—")
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .widgetURL(link("dashboard"))
    }
}

struct DashboardWidgetView: View {
    var entry: Entry

    var body: some View {
        let r = entry.look.reading
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                Text("Nova Stats")
                    .font(.system(size: 17, weight: .bold))
                    .foregroundStyle(Nova.sun)
                Spacer()
                Text("\(Probe.shared.chip) · \(entry.age >= 15 ? ago(entry.age) : r.date.formatted(date: .omitted, time: .shortened))")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(Nova.textLo)
            }
            HStack {
                RingColumn(title: "CPU", value: r.cpu, temp: r.temps.cpu, size: 78)
                Spacer()
                RingColumn(title: "GPU", value: r.gpu, temp: r.temps.gpu, size: 78)
                Spacer()
                RingColumn(title: "RAM", value: r.memory.fraction, size: 78)
            }
            .padding(.horizontal, 8)
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("CPU, last hour")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Nova.textMid)
                    Spacer()
                    if let app = entry.look.app?.topApp {
                        Text("Top: \(app)")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(Nova.textLo)
                            .lineLimit(1)
                    }
                }
                TrailChart(points: entry.look.trail, end: entry.date, hours: 1, top: 1,
                           lines: [TrailLine(color: Nova.sun) { $0.cpu }])
            }
            .padding(12)
            .glass(14)
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 6) {
                    InfoRow(icon: "arrow.down", color: Nova.down, text: formatRate(r.net.down))
                    InfoRow(icon: "arrow.up", color: Nova.up, text: formatRate(r.net.up))
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                VStack(alignment: .leading, spacing: 6) {
                    InfoRow(icon: "bolt.fill", text: r.battery.systemWatts.map(formatWatts) ?? "—")
                    InfoRow(icon: "internaldrive", text: "\(formatBytes(r.disk.free)) free")
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .widgetURL(link("dashboard"))
    }
}

// MARK: benchmark and games

struct BenchmarkView: View {
    var entry: Entry

    var body: some View {
        let runs = entry.look.app?.benchmarks.compactMap { HistoryMetric.cpu.value($0) } ?? []
        VStack(alignment: .leading, spacing: 4) {
            WidgetTitle(icon: "speedometer", title: "Benchmark")
            Spacer(minLength: 0)
            Text(runs.first.map(formatPoints) ?? "—")
                .font(.system(size: 28, weight: .semibold).monospacedDigit())
                .foregroundStyle(Nova.sun)
                .widgetAccentable()
                .minimumScaleFactor(0.7)
                .lineLimit(1)
            Text(runs.count > 1 ? "CPU points, \(change(runs[0], runs[1]))" : runs.isEmpty ? "Not run yet" : "CPU points")
                .font(.system(size: 10, weight: .medium).monospacedDigit())
                .foregroundStyle(Nova.textLo)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Spacer(minLength: 0)
            RunButton(running: entry.look.testing)
        }
        .widgetURL(link("tests"))
    }
}

func change(_ new: Double, _ old: Double) -> String {
    let percent = old > 0 ? (new / old - 1) * 100 : 0
    return String(format: "%@%.1f%%", percent >= 0 ? "+" : "−", abs(percent))
}

struct RunButton: View {
    var running: Bool

    var body: some View {
        Button(intent: RunBenchmarkIntent()) {
            Text(running ? "Running…" : "Run")
                .font(.system(size: 12, weight: .semibold))
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(OutlineTile())
        .disabled(running)
    }
}

struct BenchmarkWideView: View {
    var entry: Entry

    var body: some View {
        let runs = entry.look.app?.benchmarks ?? []
        VStack(alignment: .leading, spacing: 10) {
            WidgetTitle(icon: "speedometer", title: "Benchmark") {
                Text(runs.first.map { $0.date.formatted(date: .abbreviated, time: .shortened) } ?? "Not run yet")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(Nova.textLo)
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
                ForEach(HistoryMetric.allCases, id: \.self) { metric in
                    SmallStat(label: metric.title, value: runs.lazy.compactMap(metric.value).first.map(metric.format) ?? "—",
                              color: metric == .cpu ? Nova.sun : Nova.textHi)
                }
            }
            Spacer(minLength: 0)
            RunButton(running: entry.look.testing)
        }
        .widgetURL(link("tests"))
    }
}

struct SessionView: View {
    var entry: Entry

    var body: some View {
        if let s = entry.look.app?.session {
            VStack(alignment: .leading, spacing: 9) {
                WidgetTitle(icon: "gamecontroller.fill", title: s.game) {
                    Text("\(s.start.formatted(date: .abbreviated, time: .omitted)) · \(formatSession(s.duration))")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(Nova.textLo)
                        .layoutPriority(1)
                }
                HStack(spacing: 8) {
                    SmallStat(label: "Average FPS", value: s.fpsAvg.map { "\(Int($0.rounded()))" } ?? "—", color: Nova.sun)
                    SmallStat(label: "Low FPS", value: s.fpsLow.map { "\(Int($0.rounded()))" } ?? "—")
                    SmallStat(label: "GPU", value: formatPercent(s.gpuAvg))
                    SmallStat(label: "Hottest", value: formatTemp(s.cpuTempPeak), color: Nova.heat(s.cpuTempPeak))
                }
                LineChart(series: [Series(color: Nova.sun, values: s.tempCurve)], window: max(s.tempCurve.count, 2), maxValue: 110)
                Text("CPU temperature while you played")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(Nova.textLo)
            }
            .widgetURL(link("session"))
        } else {
            VStack(spacing: 12) {
                Text("Play with game mode on, and how it ran shows up here.")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Nova.textMid)
                    .multilineTextAlignment(.center)
                Toggle(isOn: entry.look.gameMode, intent: GameModeIntent(!entry.look.gameMode)) {
                    Text(entry.look.gameMode ? "Stop game mode" : "Start game mode")
                        .font(.system(size: 12, weight: .semibold))
                }
                .toggleStyle(TileToggle())
                .frame(width: 150)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .widgetURL(link("dashboard"))
        }
    }
}

// MARK: buttons

struct ButtonsView: View {
    var entry: Entry
    var wide = false

    var body: some View {
        let look = entry.look
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: wide ? 4 : 2), spacing: 8) {
            Toggle(isOn: look.gameMode, intent: GameModeIntent(!look.gameMode)) {
                Tile(icon: "gamecontroller.fill", title: "Game mode", tall: wide)
            }
            .toggleStyle(TileToggle())
            Toggle(isOn: look.overlay, intent: OverlayIntent(!look.overlay)) {
                Tile(icon: "rectangle.inset.topleft.filled", title: "Overlay", tall: wide)
            }
            .toggleStyle(TileToggle())
            Button(intent: RunBenchmarkIntent()) {
                Tile(icon: "speedometer", title: look.testing ? "Running…" : "Benchmark", tall: wide)
            }
            .buttonStyle(OutlineTile(active: look.testing))
            .disabled(look.testing)
            Button(intent: CheckupIntent()) {
                Tile(icon: "stethoscope", title: "Why slow?", tall: wide)
            }
            .buttonStyle(OutlineTile())
        }
        .widgetURL(link("dashboard"))
    }
}

struct Tile: View {
    var icon: String
    var title: String
    var tall: Bool

    var body: some View {
        VStack(spacing: tall ? 10 : 6) {
            Image(systemName: icon)
                .font(.system(size: tall ? 22 : 17, weight: .medium))
                .frame(height: tall ? 26 : 20)
            Text(title)
                .font(.system(size: 10, weight: .semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, minHeight: tall ? 118 : 48)
    }
}

// the app's own button: a thin white outline, white all over while it's on
struct OutlineTile: ButtonStyle {
    var active = false

    func makeBody(configuration: Configuration) -> some View {
        TileFace(active: active, pressed: configuration.isPressed) { configuration.label }
    }
}

struct TileToggle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        TileFace(active: configuration.isOn, pressed: false) { configuration.label }
    }
}

struct TileFace<Content: View>: View {
    var active: Bool
    var pressed: Bool
    @ViewBuilder var content: Content

    var body: some View {
        content
            .foregroundStyle(active ? Color.black : .white)
            .padding(.horizontal, 4)
            .padding(.vertical, 7)
            .frame(maxWidth: .infinity)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(.white.opacity(active ? 1 : pressed ? 0.16 : 0.05)))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(.white.opacity(active ? 0 : 0.35)))
            .contentShape(Rectangle())
    }
}

// MARK: widgets

struct Sized<Small: View, Wide: View>: View {
    @Environment(\.widgetFamily) private var family
    @ViewBuilder var small: Small
    @ViewBuilder var wide: Wide

    var body: some View {
        if family == .systemMedium { wide } else { small }
    }
}

// kind stays the same forever: placed widgets are remembered by it
private func widget<V: View>(_ kind: String, _ name: String, _ about: String, _ sizes: [WidgetFamily],
                             @ViewBuilder _ content: @escaping (Entry) -> V) -> some WidgetConfiguration {
    StaticConfiguration(kind: kind, provider: Provider()) { entry in
        content(entry).containerBackground(for: .widget) { WidgetSky() }
    }
    .configurationDisplayName(name)
    .description(about)
    .supportedFamilies(sizes)
}

struct CPUWidget: Widget {
    var body: some WidgetConfiguration {
        widget("cpu", "CPU", "CPU load, temperature and the busiest app.", [.systemSmall]) { CPUView(entry: $0) }
    }
}

struct MemoryWidget: Widget {
    var body: some WidgetConfiguration {
        widget("memory", "Memory", "How much memory is in use.", [.systemSmall]) { MemoryView(entry: $0) }
    }
}

struct SystemWidget: Widget {
    var body: some WidgetConfiguration {
        widget("system", "System", "CPU, GPU, memory, network and disk at a glance.", [.systemMedium]) { SystemView(entry: $0) }
    }
}

struct DashboardWidget: Widget {
    var body: some WidgetConfiguration {
        widget("dashboard", "Dashboard", "Everything, plus the last hour of CPU.", [.systemLarge]) { DashboardWidgetView(entry: $0) }
    }
}

struct BatteryWidget: Widget {
    var body: some WidgetConfiguration {
        widget("battery", "Battery and power", "Charge, time left and what the whole Mac uses.", [.systemSmall, .systemMedium]) { entry in
            Sized { BatteryView(entry: entry) } wide: { BatteryWideView(entry: entry) }
        }
    }
}

struct TempWidget: Widget {
    var body: some WidgetConfiguration {
        widget("temperatures", "Temperatures", "How hot the CPU, GPU, SSD and battery are.", [.systemSmall, .systemMedium]) { entry in
            Sized { TempView(entry: entry) } wide: { TempWideView(entry: entry) }
        }
    }
}

struct NetworkWidget: Widget {
    var body: some WidgetConfiguration {
        widget("network", "Network", "Download and upload over the last hour.", [.systemSmall, .systemMedium]) { entry in
            Sized { NetworkView(entry: entry) } wide: { NetworkWideView(entry: entry) }
        }
    }
}

struct StorageWidget: Widget {
    var body: some WidgetConfiguration {
        widget("storage", "Storage", "How full the disk is.", [.systemSmall]) { StorageView(entry: $0) }
    }
}

struct BenchmarkWidget: Widget {
    var body: some WidgetConfiguration {
        widget("benchmark", "Benchmark", "Your last scores, and a button to run it again.", [.systemSmall, .systemMedium]) { entry in
            Sized { BenchmarkView(entry: entry) } wide: { BenchmarkWideView(entry: entry) }
        }
    }
}

struct SessionWidget: Widget {
    var body: some WidgetConfiguration {
        widget("session", "Last game", "How your last game ran: FPS, load and heat.", [.systemMedium]) { SessionView(entry: $0) }
    }
}

struct ButtonsWidget: Widget {
    var body: some WidgetConfiguration {
        widget("buttons", "Buttons", "Game mode, overlay, benchmark and a checkup, one click away.", [.systemSmall, .systemMedium]) { entry in
            Sized { ButtonsView(entry: entry) } wide: { ButtonsView(entry: entry, wide: true) }
        }
    }
}

// after an update macOS goes on asking the old widget process and then refuses
// what it draws, so widgets froze and went blank. only a new path makes it start
// the new one, that's why the file has the build number in its name
@main
struct NovaStatsWidgets: WidgetBundle {
    var body: some Widget {
        CPUWidget()
        MemoryWidget()
        SystemWidget()
        DashboardWidget()
        BatteryWidget()
        TempWidget()
        NetworkWidget()
        StorageWidget()
        MoreWidgets().body
    }
}

// a bundle takes ten at most, so the rest sits in a second one
struct MoreWidgets: WidgetBundle {
    var body: some Widget {
        BenchmarkWidget()
        SessionWidget()
        ButtonsWidget()
        if #available(macOS 26, *) {
            GameModeControl()
            OverlayControl()
            BenchmarkControl()
            CheckupControl()
            DashboardControl()
        }
    }
}

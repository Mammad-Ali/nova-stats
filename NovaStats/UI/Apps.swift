import SwiftUI

enum AppIcons {
    private static var cache: [String: NSImage] = [:]

    static func icon(_ path: String) -> NSImage {
        if let known = cache[path] { return known }
        let image = NSWorkspace.shared.icon(forFile: path)
        cache[path] = image
        return image
    }
}

enum AppSort: String, CaseIterable {
    case memory, cpu, gpu, power

    static let available = allCases.filter { ProcessReader.countsPower || $0 == .memory || $0 == .cpu }

    var title: String {
        switch self {
        case .memory: "Memory"
        case .cpu: "CPU"
        case .gpu: "GPU"
        case .power: "Power"
        }
    }

    func apps(_ top: TopApps) -> [AppUsage] {
        switch self {
        case .memory: top.memory
        case .cpu: top.cpu
        case .gpu: top.gpu
        case .power: top.power
        }
    }

    func value(_ app: AppUsage) -> Double {
        switch self {
        case .memory: app.memory
        case .cpu: app.cpu
        case .gpu: app.gpu
        case .power: app.watts
        }
    }

    func text(_ app: AppUsage) -> String {
        switch self {
        case .memory: formatMemory(app.memory)
        case .cpu: formatShare(app.cpu)
        case .gpu: formatShare(min(app.gpu, 1))
        case .power: formatSmallWatts(app.watts)
        }
    }

    // a full bar, so a quiet mac doesn't look busy
    var least: Double {
        switch self {
        case .memory: 1
        case .cpu: 0.01
        case .gpu: 0.02
        case .power: 0.2
        }
    }
}

// the busiest apps. on the memory page people pick what counts, the gpu and
// battery pages show their own list
struct AppsCard: View {
    var only: AppSort? = nil
    var title = "Apps"
    var note: String? = nil
    @Environment(Monitor.self) private var m
    @AppStorage("appSort") private var picked = AppSort.memory

    var body: some View {
        let sort = only ?? (AppSort.available.contains(picked) ? picked : .memory)
        let apps = sort.apps(m.apps)
        let top = max(apps.first.map(sort.value) ?? 0, sort.least)
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                CardHeader(icon: "list.bullet.rectangle", title: title)
                if only == nil {
                    PillPicker(options: AppSort.available, label: \.title, selection: $picked, small: true)
                }
            }
            if apps.isEmpty {
                Text(m.apps.memory.isEmpty ? "Measuring…" : "Nothing right now")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Nova.textLo)
            }
            ScrollView {
                VStack(spacing: 12) {
                    ForEach(apps) { app in
                        AppRow(app: app, value: sort.text(app), fraction: sort.value(app) / top)
                    }
                }
            }
            .scrollIndicators(.never)
            if let note {
                Text(note)
                    .font(.system(size: 11))
                    .foregroundStyle(Nova.textLo)
            }
        }
        .card()
    }
}

struct AppRow: View {
    var app: AppUsage
    var value: String
    var fraction: Double

    var body: some View {
        HStack(spacing: 10) {
            AppIconView(path: app.path)
            VStack(spacing: 5) {
                HStack {
                    Text(app.name)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(Nova.textHi)
                        .lineLimit(1)
                    Spacer(minLength: 8)
                    Text(value)
                        .font(.system(size: 13, weight: .semibold).monospacedDigit())
                        .foregroundStyle(Nova.textHi)
                }
                Meter(value: fraction, height: 3)
            }
        }
        .help(app.name == "WindowServer" ? "Part of macOS. It draws every window on your screen." : "")
    }
}

struct AppIconView: View {
    var path: String?

    var body: some View {
        Group {
            if let path {
                Image(nsImage: AppIcons.icon(path))
                    .resizable()
            } else {
                Image(systemName: "gearshape.fill")
                    .font(.system(size: 13))
                    .foregroundStyle(Nova.textLo)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(.white.opacity(0.06)))
            }
        }
        .frame(width: 24, height: 24)
    }
}

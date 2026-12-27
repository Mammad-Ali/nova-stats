import AppIntents
import AppKit

// what the buttons on widgets and in control center do. nova stats does the
// work, these only hand it a link. it starts in the background if it's closed
enum NovaApp {
    // Nova Stats.app/Contents/PlugIns/this one
    static let url = Bundle.main.bundleURL.deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()

    static func open(_ action: String, inFront: Bool = false, until done: (Look) -> Bool = { _ in true }) async {
        let config = NSWorkspace.OpenConfiguration()
        config.activates = inFront
        config.addsToRecentItems = false
        _ = try? await NSWorkspace.shared.open([URL(string: "novastats://" + action)!], withApplicationAt: url, configuration: config)
        // macOS draws the widget again as soon as this returns, so wait for the new state
        for _ in 0..<50 where !done(Probe.shared.state()) {
            try? await Task.sleep(for: .milliseconds(100))
        }
    }
}

struct GameModeIntent: SetValueIntent {
    static var title: LocalizedStringResource = "Game mode"
    static var isDiscoverable = false // the app brings its own actions for shortcuts
    @Parameter(title: "On") var value: Bool

    init() {}
    init(_ value: Bool) { self.value = value }

    func perform() async throws -> some IntentResult {
        let on = value
        await NovaApp.open(on ? "game-on" : "game-off") { $0.gameMode == on }
        return .result()
    }
}

struct OverlayIntent: SetValueIntent {
    static var title: LocalizedStringResource = "Overlay"
    static var isDiscoverable = false
    @Parameter(title: "On") var value: Bool

    init() {}
    init(_ value: Bool) { self.value = value }

    func perform() async throws -> some IntentResult {
        let on = value
        await NovaApp.open(on ? "overlay-on" : "overlay-off") { $0.overlay == on }
        return .result()
    }
}

struct RunBenchmarkIntent: AppIntent {
    static var title: LocalizedStringResource = "Run benchmark"
    static var isDiscoverable = false

    func perform() async throws -> some IntentResult {
        await NovaApp.open("benchmark", inFront: true) { $0.testing }
        return .result()
    }
}

struct CheckupIntent: AppIntent {
    static var title: LocalizedStringResource = "Why is my Mac slow?"
    static var isDiscoverable = false

    func perform() async throws -> some IntentResult {
        await NovaApp.open("checkup", inFront: true)
        return .result()
    }
}

struct DashboardIntent: AppIntent {
    static var title: LocalizedStringResource = "Open Nova Stats"
    static var isDiscoverable = false

    func perform() async throws -> some IntentResult {
        await NovaApp.open("dashboard", inFront: true)
        return .result()
    }
}

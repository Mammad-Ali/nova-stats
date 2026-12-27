import AppKit

// novastats:// links. widgets and control center use them
enum Links {
    // a button that only switches something shouldn't bring up the dashboard
    static private(set) var quiet = false

    static func open(_ url: URL) {
        let game = GameMode.shared
        switch url.host() ?? "" {
        case "game-on":
            quiet = true
            if !game.active { game.toggle() }
        case "game-off":
            quiet = true
            game.stop()
        case "overlay-on":
            quiet = true
            if game.active { game.overlayHidden = false } else { game.toggle() }
        case "overlay-off":
            quiet = true
            game.overlayHidden = true
        case "benchmark":
            UIState.shared.tab = .tests
            Windows.shared.showDashboard()
            TestLab.shared.runBenchmark()
        case "checkup":
            Windows.shared.showCheckup()
        case "session":
            if let report = game.reports.first {
                quiet = true
                ReportWindow.shared.show(report)
            } else {
                Windows.shared.showDashboard()
            }
        case let place:
            if let tab = Tab.allCases.first(where: { "\($0)" == place }) { UIState.shared.tab = tab }
            Windows.shared.showDashboard()
        }
    }
}

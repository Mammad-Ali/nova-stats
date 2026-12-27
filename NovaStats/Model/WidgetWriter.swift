import Foundation
import WidgetKit

// hands the widgets what the app knows. while the app is closed they measure
// for themselves
final class WidgetWriter {
    static let shared = WidgetWriter()

    private var data = WidgetData()
    private var lastWrite = 0.0
    private var sent = Doing()
    private let queue = DispatchQueue(label: "novastats.widgets", qos: .utility)

    // what the buttons show, so a change goes out at once
    private struct Doing: Equatable {
        var gameMode = false
        var overlay = false
        var testing = false
        var benchmark: Date?
        var session: Date?
        var fahrenheit = false
    }

    // called after every sample. new numbers go out once a minute, and not at
    // all while nobody can see them
    func update(_ m: Monitor) {
        let now = ProcessInfo.processInfo.systemUptime
        let doing = Doing(gameMode: GameMode.shared.active, overlay: GameMode.shared.overlayVisible,
                          testing: TestLab.shared.running, benchmark: TestLab.shared.benchmarks.first?.date,
                          session: GameMode.shared.reports.first?.start, fahrenheit: TempUnit.fahrenheit)
        guard m.history.cpu.count >= 3, doing != sent || (now - lastWrite >= 60 && !m.screenAsleep) else { return }
        let buttons = doing != sent
        lastWrite = now
        sent = doing

        data.reading = minute(m)
        data.minutes.append(Point(data.reading))
        if data.minutes.count > 60 { data.minutes.removeFirst(data.minutes.count - 60) }
        data.topApp = m.apps.cpu.first?.name
        data.topAppCPU = m.apps.cpu.first?.cpu ?? 0
        data.fahrenheit = doing.fahrenheit
        data.gameMode = doing.gameMode
        data.overlay = doing.overlay
        data.testing = doing.testing
        data.benchmarks = Array(TestLab.shared.benchmarks.prefix(8))
        data.session = GameMode.shared.reports.first
        let data = data
        queue.async {
            data.save()
            WidgetCenter.shared.reloadAllTimelines()
            if buttons, #available(macOS 26, *) { ControlCenter.shared.reloadAllControls() }
        }
    }

    // load and speeds jump around every second, so widgets get the last minute's average
    private func minute(_ m: Monitor) -> Reading {
        func average(_ list: [Double]) -> Double {
            let last = list.suffix(60)
            return last.isEmpty ? 0 : last.reduce(0, +) / Double(last.count)
        }
        var r = Reading()
        r.cpu = average(m.history.cpu)
        r.gpu = average(m.history.gpu)
        r.memory = m.memory
        r.disk = m.disk
        r.disk.read = average(m.history.read)
        r.disk.write = average(m.history.write)
        r.net = m.net
        r.net.down = average(m.history.down)
        r.net.up = average(m.history.up)
        r.temps = m.temps
        r.battery = m.battery
        return r
    }
}

import SwiftUI
import WidgetKit

// the same buttons for control center and the menu bar

@available(macOS 26, *)
struct GameModeControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "control.game", provider: AppState { $0.gameMode }) { on in
            ControlWidgetToggle("Game mode", isOn: on, action: GameModeIntent()) { on in
                Label(on ? "On" : "Off", systemImage: "gamecontroller.fill")
            }
            .tint(Nova.sun)
        }
        .displayName("Game mode")
        .description("Shows your stats over the game and records a report.")
    }
}

@available(macOS 26, *)
struct OverlayControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "control.overlay", provider: AppState { $0.overlay }) { on in
            ControlWidgetToggle("Overlay", isOn: on, action: OverlayIntent()) { on in
                Label(on ? "Shown" : "Hidden", systemImage: "rectangle.inset.topleft.filled")
            }
            .tint(Nova.sun)
        }
        .displayName("Overlay")
        .description("Shows or hides the stats over your game.")
    }
}

@available(macOS 26, *)
struct BenchmarkControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "control.benchmark") {
            ControlWidgetButton(action: RunBenchmarkIntent()) {
                Label("Benchmark", systemImage: "speedometer")
            }
        }
        .displayName("Benchmark")
        .description("Runs every benchmark, about 80 seconds.")
    }
}

@available(macOS 26, *)
struct CheckupControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "control.checkup") {
            ControlWidgetButton(action: CheckupIntent()) {
                Label("Why is my Mac slow?", systemImage: "stethoscope")
            }
        }
        .displayName("Why is my Mac slow?")
        .description("Checks heat, memory, apps, disk and battery.")
    }
}

@available(macOS 26, *)
struct DashboardControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "control.dashboard") {
            ControlWidgetButton(action: DashboardIntent()) {
                Label("Nova Stats", systemImage: "gauge.with.dots.needle.33percent")
            }
        }
        .displayName("Nova Stats")
        .description("Opens the dashboard.")
    }
}

struct AppState: ControlValueProvider {
    let previewValue = false
    var value: (Look) -> Bool

    init(_ value: @escaping (Look) -> Bool) { self.value = value }

    func currentValue() async throws -> Bool { value(Probe.shared.state()) }
}

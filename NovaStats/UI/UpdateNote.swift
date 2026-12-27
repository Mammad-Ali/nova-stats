import SwiftUI

// a capsule in the dashboard's header
struct HeaderNote<Content: View>: View {
    var close: (() -> Void)? = nil
    @ViewBuilder var content: Content

    var body: some View {
        HStack(spacing: 8) {
            content
            if let close {
                Button(action: close) {
                    Image(systemName: "xmark")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(Nova.textLo)
                }
                .buttonStyle(.plain)
            }
        }
        .font(.system(size: 12, weight: .semibold).monospacedDigit())
        .foregroundStyle(Nova.textHi)
        .fixedSize()
        .padding(.leading, 14)
        .padding(.trailing, close == nil ? 14 : 10)
        .padding(.vertical, 7)
        .background(Capsule().fill(.white.opacity(0.06)))
        .overlay(Capsule().strokeBorder(.white.opacity(0.1)))
    }
}

struct UpdateNote: View {
    @State private var updates = Updates.shared

    var body: some View {
        switch updates.step {
        case .found:
            HeaderNote(close: updates.close) {
                Text("Version \(updates.version) is \(updates.ready ? "ready" : "out")")
                Button(updates.ready ? "Restart" : "Update") { updates.install() }
                    .buttonStyle(SmallButton(active: true))
            }
        case .loading(let part):
            HeaderNote {
                Text("Getting version \(updates.version)")
                Meter(value: part, height: 4)
                    .frame(width: 70)
            }
        case .installing:
            HeaderNote { Text("Installing, back in a second…") }
        case .failed(let reason):
            HeaderNote(close: updates.close) {
                Text("The update didn't work")
                    .help(reason)
                Button("Download it") { NSWorkspace.shared.open(Updates.page) }
                    .buttonStyle(SmallButton())
            }
        case .wrongPlace:
            HeaderNote(close: updates.close) { Text("Move Nova Stats into Applications to update it") }
        case .none where updates.fresh:
            HeaderNote(close: updates.close) {
                Text("Updated to \(Updates.current)")
                Button("What's new") {
                    NSWorkspace.shared.open(Updates.page)
                    updates.close()
                }
                .buttonStyle(SmallButton())
            }
        case .none, .checking, .latest, .noAnswer:
            EmptyView()
        }
    }
}

struct UpdateSettings: View {
    @State private var updates = Updates.shared

    var body: some View {
        Rows {
            SwitchRow(title: "Look for new versions", subtitle: "Once a day on GitHub. Nothing about you or your Mac is sent.",
                      isOn: $updates.daily)
            SwitchRow(title: "Install them automatically", subtitle: "While the screen is off or locked, so it never gets in your way.",
                      isOn: $updates.alone)
                .disabled(!updates.daily)
            LabeledRow(title: "Version \(Updates.current)") {
                HStack(spacing: 10) {
                    Text(state)
                        .font(.system(size: 12, weight: .medium).monospacedDigit())
                        .foregroundStyle(Nova.textMid)
                        .lineLimit(1)
                    if updates.step == .found {
                        Button(updates.ready ? "Restart" : "Update") { updates.install() }
                            .buttonStyle(SmallButton(active: true))
                    } else {
                        Button("Check now") { updates.check() }
                            .buttonStyle(SmallButton())
                            .disabled(updates.step == .checking || updates.installing)
                    }
                }
            }
        }
    }

    private var state: String {
        switch updates.step {
        case .none: ""
        case .checking: "Looking…"
        case .latest: "You have the newest one"
        case .noAnswer: "No answer from GitHub, try again later"
        case .wrongPlace: "Move it into Applications first"
        case .found: "\(updates.version) is \(updates.ready ? "ready" : "out")"
        case .loading(let part): "Getting \(updates.version), \(formatPercent(part))"
        case .installing: "Installing…"
        case .failed: "That didn't work, try again later"
        }
    }
}

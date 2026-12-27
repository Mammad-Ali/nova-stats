import SwiftUI

// slides up like the settings. first it watches, then it says what it found
struct CheckupView: View {
    var maxHeight: CGFloat
    @State private var checkup = Checkup.shared
    @State private var progress = 0.0
    @State private var contentHeight: CGFloat = 240

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack {
                Text("Why is my Mac slow?")
                    .font(.system(size: 22, weight: .bold))
                    .foregroundStyle(Nova.sun)
                Spacer()
                PanelClose { Windows.shared.closeCheckup() }
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    top
                    ForEach(checkup.running ? [] : checkup.slows + checkup.watch) { FindingCard(finding: $0) }
                    let rows = checkup.running ? Checkup.Part.allCases : checkup.fine.map(\.part)
                    if !rows.isEmpty {
                        Rows {
                            ForEach(rows) { part in
                                PartRow(part: part, finding: checkup.findings.first { $0.part == part })
                            }
                        }
                    }
                    if !checkup.running, checkup.slows.isEmpty {
                        Text(checkup.advice)
                            .font(.system(size: 12))
                            .foregroundStyle(Nova.textLo)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { contentHeight = $0 }
            }
            .scrollIndicators(.never)
            .frame(height: min(contentHeight, max(maxHeight - 90, 200)))
        }
        .panel()
        .animation(.easeInOut(duration: 0.3), value: checkup.findings.count)
        .animation(.easeInOut(duration: 0.3), value: checkup.running)
        .onAppear { if checkup.running { fill() } }
        .onChange(of: checkup.running) { _, running in if running { fill() } }
    }

    private var top: some View {
        HStack(spacing: 20) {
            Ring(value: checkup.running ? progress : 1, width: 7) {
                Image(systemName: checkup.running ? "stethoscope" : checkup.slows.isEmpty ? "checkmark" : "exclamationmark")
                    .font(.system(size: 28, weight: .semibold))
                    .foregroundStyle(Nova.textHi)
                    .contentTransition(.symbolEffect(.replace))
            }
            .frame(width: 88, height: 88)
            VStack(alignment: .leading, spacing: 5) {
                Text(checkup.running ? "Watching your Mac…" : checkup.verdict)
                    .font(.system(size: 19, weight: .semibold))
                    .foregroundStyle(Nova.textHi)
                    .fixedSize(horizontal: false, vertical: true)
                Text(subtitle)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Nova.textMid)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            if !checkup.running {
                Button("Check again") { Task { await checkup.run() } }
                    .buttonStyle(SmallButton())
            }
        }
        .padding(.bottom, 4)
    }

    private var subtitle: String {
        if checkup.running { return "It takes 5 seconds. Leave the slow app open." }
        if !checkup.slows.isEmpty { return "Here's what helps." }
        switch checkup.watch.count {
        case 0: return "Right now heat, memory, apps, disk and battery all look good."
        case 1: return "One thing is worth a look."
        default: return "\(checkup.watch.count) things are worth a look."
        }
    }

    private func fill() {
        progress = 0
        withAnimation(.linear(duration: Checkup.length)) { progress = 1 }
    }
}

struct FindingCard: View {
    var finding: Checkup.Finding

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: finding.part.icon)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(finding.weight == .slows ? Color.black : Nova.sun)
                .frame(width: 38, height: 38)
                .background(RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .fill(finding.weight == .slows ? Nova.sun : .white.opacity(0.07)))
            VStack(alignment: .leading, spacing: 10) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(finding.title)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Nova.textHi)
                    Text(finding.full)
                        .font(.system(size: 13))
                        .foregroundStyle(Nova.textMid)
                        .fixedSize(horizontal: false, vertical: true)
                }
                ForEach(finding.apps.indices, id: \.self) { i in
                    let app = finding.apps[i]
                    HStack(spacing: 9) {
                        AppIconView(path: app.path)
                        Text(app.name)
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(Nova.textHi)
                            .lineLimit(1)
                        Spacer(minLength: 8)
                        Text(app.value)
                            .font(.system(size: 13, weight: .semibold).monospacedDigit())
                            .foregroundStyle(Nova.textHi)
                    }
                }
                if let fix = finding.fix {
                    Button(fix.title) { fix.open() }
                        .buttonStyle(SmallButton())
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(14)
        .glass(16)
    }
}

// one line per thing it looks at
struct PartRow: View {
    var part: Checkup.Part
    var finding: Checkup.Finding?

    var body: some View {
        HStack(spacing: 12) {
            Group {
                if let finding {
                    Image(systemName: finding.weight == .fine ? "checkmark" : "exclamationmark")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(finding.weight == .fine ? Nova.textMid : Nova.sun)
                } else {
                    ProgressView()
                        .controlSize(.small)
                }
            }
            .frame(width: 16, height: 16)
            Text(part.title)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(Nova.textHi)
                .frame(width: 118, alignment: .leading)
            Text(finding.map { $0.weight == .fine ? $0.text : $0.title } ?? "Watching")
                .font(.system(size: 13).monospacedDigit())
                .foregroundStyle(finding == nil ? Nova.textLo : Nova.textMid)
                .lineLimit(1)
            Spacer(minLength: 0)
        }
    }
}

struct PanelClose: View {
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "xmark")
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(Nova.textMid)
                .frame(width: 30, height: 30)
                .background(Circle().fill(.white.opacity(0.08)))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .keyboardShortcut(.cancelAction)
        .help("Close  esc")
    }
}

extension View {
    // the look of everything that slides up over the dashboard
    func panel() -> some View {
        padding(22)
            .frame(width: 620)
            .background(RoundedRectangle(cornerRadius: 26, style: .continuous).fill(Color(white: 0.035)))
            .overlay(RoundedRectangle(cornerRadius: 26, style: .continuous).strokeBorder(.white.opacity(0.1)))
            .shadow(color: .black.opacity(0.7), radius: 40, y: 12)
            .environment(\.colorScheme, .dark)
    }
}

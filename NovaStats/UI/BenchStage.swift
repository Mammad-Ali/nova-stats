import SwiftUI

// the show over the dashboard while a benchmark runs
struct BenchStage: View {
    @Environment(Monitor.self) private var m
    @State private var lab = TestLab.shared
    @State private var live = LiveSpeed()

    var body: some View {
        ZStack {
            StageView()
            VStack(spacing: 0) {
                shade(.top).frame(height: 210)
                Spacer()
                shade(.bottom).frame(height: 170)
            }
            .allowsHitTesting(false)
            VStack {
                header
                Spacer()
                footer
            }
            .padding(.horizontal, 28)
            .padding(.top, 62)
            .padding(.bottom, 24)
        }
        .background(.black)
        .onAppear { live.start() }
        .onDisappear { live.stop() }
    }

    private var header: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 5) {
                Text(kind.title)
                    .font(.system(size: 30, weight: .bold))
                    .foregroundStyle(Nova.sun)
                Text(live.act?.title ?? "Next up")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Nova.textHi)
                Text(live.act?.detail ?? "A short break, so the chip can cool down first.")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Nova.textMid)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                Text(live.speed ?? " ")
                    .font(.system(size: 44, weight: .semibold).monospacedDigit())
                    .foregroundStyle(Nova.textHi)
                Text(live.speed == nil ? " " : live.act?.unit ?? " ")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Nova.textMid)
                HStack(spacing: 8) {
                    Chip(text: "CPU \(formatTemp(m.temps.cpu))", color: Nova.heat(m.temps.cpu))
                    Chip(text: m.battery.systemWatts.map(formatWatts) ?? "—")
                }
                .padding(.top, 6)
            }
        }
    }

    private var footer: some View {
        VStack(spacing: 14) {
            HStack(spacing: 22) {
                ForEach(lab.benchKinds) { step($0) }
                Spacer()
                Button(lab.stopping ? "Stopping…" : "Stop") { lab.stop() }
                    .buttonStyle(OutlineButton())
                    .keyboardShortcut(.cancelAction)
                    .disabled(lab.stopping)
                    .help("Stop the benchmark  esc")
            }
            GeometryReader { geo in
                Capsule().fill(.white.opacity(0.12))
                Capsule().fill(Nova.sun).frame(width: max(geo.size.width * live.progress, 4))
            }
            .frame(height: 4)
        }
    }

    private func step(_ step: BenchKind) -> some View {
        let at = lab.benchKinds.firstIndex(of: step) ?? 0, now = lab.benchKinds.firstIndex(of: kind) ?? 0
        return HStack(spacing: 6) {
            Image(systemName: at < now ? "checkmark.circle.fill" : at == now ? "circle.inset.filled" : "circle")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(at <= now ? Nova.sun : Nova.textLo)
            Text(step.title)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(at == now ? Nova.textHi : at < now ? Nova.textMid : Nova.textLo)
        }
    }

    // the last test's name stays up while the stage slides away
    private var kind: BenchKind {
        if case .benchmark(let kind) = lab.phase { return kind }
        return lab.benchKinds.last ?? .cpu
    }

    private func shade(_ edge: UnitPoint) -> some View {
        LinearGradient(colors: [.black.opacity(0.85), .black.opacity(0)], startPoint: edge, endPoint: edge == .top ? .bottom : .top)
    }
}

// the speed over the last second and a half, read from the running test
@Observable
final class LiveSpeed {
    private(set) var act: BenchFeed.Act?
    private(set) var speed: String?
    private(set) var progress = 0.0

    @ObservationIgnored private var timer: Timer?
    @ObservationIgnored private var id = -1
    @ObservationIgnored private var lastCount = 0.0
    @ObservationIgnored private var seen: [(time: Double, work: Double)] = []

    func start() {
        let timer = Timer(timeInterval: 0.1, repeats: true) { [weak self] _ in self?.tick() }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
        tick()
    }

    func stop() {
        timer?.invalidate()
        timer = nil
    }

    private func tick() {
        guard TestLab.shared.benchmarking else { return }
        let state = BenchFeed.shared.read().state
        if state.id != id {
            id = state.id
            seen = []
            speed = nil
            act = state.act
        }
        // a new test shows up right away, the numbers move three times a second
        let now = ProcessInfo.processInfo.systemUptime
        guard now - lastCount >= 0.28 else { return }
        lastCount = now
        progress = TestLab.shared.benchProgress
        guard let act else { return }
        seen.append((now, state.work))
        if seen.count > 6 { seen.removeFirst() }
        guard seen.count > 2, let first = seen.first, now > first.time else { return }
        speed = act.format((state.work - first.work) / (now - first.time))
    }
}

extension BenchFeed.Act {
    var title: String {
        switch self {
        case .threads(.integer, _): "Whole-number math"
        case .threads(.float, _): "Decimal math"
        case .threads(.sort, _): "Sorting lists"
        case .picture: "Drawing a 3D chip"
        case .batches: "Raw math"
        case .scene: "Live 3D scene"
        case .matrix: "Multiplying tables of numbers"
        case .video: "Making a 4K video"
        case .copy: "Copying memory"
        case .write: "Writing a 4 GB file"
        case .read: "Reading the file back"
        }
    }

    var detail: String {
        switch self {
        case .threads(let kernel, let count):
            (count == 1 ? "One core on its own. " : "All \(count) cores at once, a lane for each. ")
                + (kernel == .sort ? "One block is 1,536 sorted lists." : "One block is 50 million steps.")
        case .picture: "Each core draws one square at a time, and every round makes the picture cleaner."
        case .batches: "One block is 17 billion operations."
        case .scene: "The same chip, drawn in 2560 × 1440 as many times a second as the GPU can."
        case .matrix: "What AI apps do all day. One block is a 2,048 × 2,048 table, and its height comes from the result."
        case .video: "The video engine packs the clip into HEVC, frame by frame."
        case .copy: "Every core moves data at once. One block is 1 GB."
        case .write, .read: "One block is 8 MB of the file."
        }
    }

    var unit: String {
        switch self {
        case .threads: "points"
        case .picture: "million rays a second"
        case .batches, .matrix: "TFLOPS"
        case .scene, .video: "frames a second"
        case .copy, .write, .read: "GB/s"
        }
    }

    func format(_ rate: Double) -> String {
        switch self {
        case .threads(let kernel, _): formatPoints(rate / CPUReference.rate(kernel) * 3000)
        case .picture: String(format: "%.1f", rate / 1e6)
        case .batches, .matrix: String(format: "%.2f", rate / 1e12)
        case .scene, .video: String(format: "%.0f", rate)
        case .copy: String(format: "%.0f", rate / 1e9)
        case .write, .read: String(format: "%.1f", rate / 1e9)
        }
    }
}

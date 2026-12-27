import SwiftUI
import WidgetKit

// black with a few faint stars, like Nova
struct WidgetSky: View {
    var body: some View {
        Canvas { ctx, size in
            var seed: UInt64 = 3
            func next() -> Double {
                seed = seed &* 6364136223846793005 &+ 1442695040888963407
                return Double(seed >> 11) / Double(1 << 53)
            }
            for _ in 0..<Int(size.width * size.height / 900) {
                let r = next() < 0.1 ? 1.1 : 0.6
                ctx.fill(Path(ellipseIn: CGRect(x: next() * size.width, y: next() * size.height, width: r * 2, height: r * 2)),
                         with: .color(.white.opacity(0.15 + next() * 0.4)))
            }
        }
        .background(.black)
    }
}

struct WidgetRing: View {
    var value: Double
    var color: Color = Nova.sun
    var size: CGFloat = 96
    var width: CGFloat = 9
    var font: CGFloat = 24

    var body: some View {
        ZStack {
            Ring(value: value, color: color, width: width) { EmptyView() }
                .widgetAccentable()
            Text(formatPercent(value))
                .font(.system(size: font, weight: .semibold).monospacedDigit())
                .foregroundStyle(Nova.textHi)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .padding(.horizontal, width + 4) // 100% gets smaller before it touches the ring
        }
        .frame(width: size, height: size)
    }
}

struct WidgetTitle<Trailing: View>: View {
    var icon: String
    var title: String
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: icon)
                .font(.system(size: 10, weight: .semibold))
            Text(title)
                .font(.system(size: 12, weight: .semibold))
                .lineLimit(1)
            Spacer(minLength: 4)
            trailing
        }
        .foregroundStyle(Nova.textMid)
    }
}

extension WidgetTitle where Trailing == EmptyView {
    init(icon: String, title: String) {
        self.init(icon: icon, title: title) { EmptyView() }
    }
}

struct TempText: View {
    var value: Double?
    var size: CGFloat = 12

    var body: some View {
        Text(formatTemp(value))
            .font(.system(size: size, weight: .semibold).monospacedDigit())
            .foregroundStyle(Nova.heat(value))
    }
}

// the grey line at the bottom. once the numbers get old it says so instead
struct Footer: View {
    var entry: Entry
    var text: String

    var body: some View {
        Text(entry.age >= 15 ? ago(entry.age) : text)
            .font(.system(size: 10, weight: .medium).monospacedDigit())
            .foregroundStyle(Nova.textLo)
            .lineLimit(1)
            .minimumScaleFactor(0.8)
    }
}

func ago(_ minutes: Int) -> String {
    minutes < 1 ? "now" : formatMinutes(minutes) + " ago"
}

struct InfoRow: View {
    var icon: String
    var color: Color = Nova.textLo
    var text: String
    var size: CGFloat = 12

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: icon)
                .font(.system(size: size * 0.75, weight: .heavy))
                .foregroundStyle(color)
                .frame(width: size)
            Text(text)
                .font(.system(size: size, weight: .semibold).monospacedDigit())
                .foregroundStyle(Nova.textHi)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
    }
}

struct SmallStat: View {
    var label: String
    var value: String
    var color: Color = Nova.textHi
    var dot: Color? = nil // the line's color in the chart below

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 4) {
                Text(label)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(Nova.textLo)
                if let dot {
                    Circle().fill(dot).frame(width: 5, height: 5)
                }
            }
            Text(value)
                .font(.system(size: 12, weight: .semibold).monospacedDigit())
                .foregroundStyle(color)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.8)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct TrailLine {
    var color: Color
    var value: (Point) -> Double?
}

// a chart goes back as far as there are numbers, up to its full length
func chartHours(_ points: [Point], upTo hours: Double, end: Date) -> Double {
    guard let first = points.first else { return hours }
    return min(max(end.timeIntervalSince(first.date) / 3600, 0.25), hours)
}

func chartLength(_ hours: Double) -> String {
    let minutes = Int((hours * 60).rounded())
    return minutes < 100 ? "\(minutes) min" : "\(Int(hours.rounded())) hours"
}

// a line over real time: hours without numbers, like a night of sleep, stay empty
struct TrailChart: View {
    var points: [Point]
    var end: Date
    var hours: Double
    var top: Double? = nil
    var bottom = 0.0
    var least = 1.0 // so a quiet hour looks quiet
    var lines: [TrailLine]

    var body: some View {
        GeometryReader { geo in
            let limit = top ?? max((lines.flatMap { line in shown.compactMap(line.value) }.max() ?? 0) * 1.15, least)
            if points.isEmpty || shown.count == 1 {
                Text("The chart starts now")
                    .font(.system(size: 9.5))
                    .foregroundStyle(Nova.textLo)
                    .frame(width: geo.size.width, height: geo.size.height)
            }
            ForEach(lines.indices, id: \.self) { i in
                let runs = pieces(lines[i].value, limit, geo.size)
                Path { p in
                    for run in runs {
                        p.move(to: CGPoint(x: run[0].x, y: geo.size.height))
                        run.forEach { p.addLine(to: $0) }
                        p.addLine(to: CGPoint(x: run[run.count - 1].x, y: geo.size.height))
                        p.closeSubpath()
                    }
                }
                .fill(LinearGradient(colors: [lines[i].color.opacity(0.25), lines[i].color.opacity(0)], startPoint: .top, endPoint: .bottom))
                Path { p in
                    for run in runs {
                        p.move(to: run[0])
                        // a lonely point still gets a dot
                        if run.count == 1 { p.addLine(to: CGPoint(x: run[0].x + 0.1, y: run[0].y)) }
                        run.dropFirst().forEach { p.addLine(to: $0) }
                    }
                }
                .stroke(lines[i].color, style: StrokeStyle(lineWidth: 1.6, lineCap: .round, lineJoin: .round))
                .widgetAccentable()
            }
        }
    }

    private var span: Double { chartHours(points, upTo: hours, end: end) * 3600 }

    private var shown: [Point] {
        points.filter { end.timeIntervalSince($0.date) <= span }
    }

    private func pieces(_ value: (Point) -> Double?, _ limit: Double, _ size: CGSize) -> [[CGPoint]] {
        var runs: [[CGPoint]] = []
        var last: Date?
        let span = span
        for point in shown {
            guard let v = value(point) else { continue }
            let x = 1 - end.timeIntervalSince(point.date) / span
            let y = 1 - min(max((v - bottom) / (limit - bottom), 0), 1)
            let spot = CGPoint(x: size.width * min(max(x, 0), 1), y: size.height * y)
            if let last, point.date.timeIntervalSince(last) < 2400 {
                runs[runs.count - 1].append(spot)
            } else {
                runs.append([spot])
            }
            last = point.date
        }
        return runs
    }
}

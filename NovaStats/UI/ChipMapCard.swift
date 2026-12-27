import SwiftUI

struct ChipMapCard: View {
    @Environment(Monitor.self) private var m

    var body: some View {
        let t = m.temps
        VStack(alignment: .leading, spacing: 10) {
            CardHeader(icon: "cpu", title: "Chip heat map") {
                HeatScale()
            }
            ChipMap(performance: t.performanceCores, efficiency: t.efficiencyCores, gpu: t.gpuCores)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            HStack(spacing: 0) {
                GroupTemp(label: "Performance", values: t.performanceCores)
                GroupTemp(label: "Efficiency", values: t.efficiencyCores)
                GroupTemp(label: "GPU", values: t.gpuCores)
            }
        }
        .card()
    }
}

struct GroupTemp: View {
    var label: String
    var values: [Double?]

    var body: some View {
        let live = values.compactMap { $0 }
        let avg = live.isEmpty ? nil : live.reduce(0, +) / Double(live.count)
        VStack(alignment: .leading, spacing: 2) {
            Text("\(label) · \(values.count)")
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(Nova.textLo)
            Text(formatTemp(avg))
                .font(.system(size: 14, weight: .semibold).monospacedDigit())
                .foregroundStyle(Nova.heat(avg))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .help("Average of the \(values.count) \(label.lowercased()) sensors")
    }
}

struct HeatScale: View {
    var body: some View {
        HStack(spacing: 6) {
            Text(formatTemp(30))
            LinearGradient(colors: [30, 55, 75, 95].map { heatColor(Double($0)) }, startPoint: .leading, endPoint: .trailing)
                .frame(width: 70, height: 6)
                .clipShape(Capsule())
            Text(formatTemp(95))
        }
        .font(.system(size: 10, weight: .medium).monospacedDigit())
        .foregroundStyle(Nova.textLo)
    }
}

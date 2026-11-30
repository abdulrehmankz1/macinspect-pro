import SwiftUI
#if canImport(Charts)
import Charts
#endif

/// Line chart of per-interval benchmark samples; Swift Charts on macOS 13+, a drawn path on macOS 12.
struct SampleChart: View {
    let samples: [Double]
    let unit: String
    var tint: Color = .accentColor

    var body: some View {
        Group {
            if samples.count < 2 {
                Text("Not enough samples to chart.")
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                chart
            }
        }
        .frame(height: 110)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Benchmark samples chart")
        .accessibilityValue(accessibilitySummary)
    }

    @ViewBuilder
    private var chart: some View {
        #if canImport(Charts)
        if #available(macOS 13, *) {
            ModernSampleChart(samples: samples, tint: tint)
        } else {
            LegacySampleChart(samples: samples, tint: tint)
        }
        #else
        LegacySampleChart(samples: samples, tint: tint)
        #endif
    }

    private var accessibilitySummary: String {
        guard let low = samples.min(), let high = samples.max() else { return "No samples" }
        return "\(samples.count) samples from \(Format.number(low)) to \(Format.number(high)) \(unit)"
    }
}

#if canImport(Charts)
@available(macOS 13, *)
private struct ModernSampleChart: View {
    let samples: [Double]
    let tint: Color

    var body: some View {
        Chart {
            ForEach(samples.indices, id: \.self) { index in
                AreaMark(
                    x: .value("Interval", index + 1),
                    y: .value("Value", samples[index])
                )
                .foregroundStyle(tint.opacity(0.12))
                LineMark(
                    x: .value("Interval", index + 1),
                    y: .value("Value", samples[index])
                )
                .foregroundStyle(tint)
                .lineStyle(StrokeStyle(lineWidth: 2))
            }
        }
        .chartXAxis(.hidden)
    }
}
#endif

/// macOS 12 fallback: a scaled polyline with a soft fill.
private struct LegacySampleChart: View {
    let samples: [Double]
    let tint: Color

    var body: some View {
        GeometryReader { proxy in
            let points = Self.points(for: samples, in: proxy.size)
            ZStack {
                Path { path in
                    guard let first = points.first, let last = points.last else { return }
                    path.move(to: CGPoint(x: first.x, y: proxy.size.height))
                    points.forEach { path.addLine(to: $0) }
                    path.addLine(to: CGPoint(x: last.x, y: proxy.size.height))
                    path.closeSubpath()
                }
                .fill(tint.opacity(0.12))
                Path { path in
                    guard let first = points.first else { return }
                    path.move(to: first)
                    points.dropFirst().forEach { path.addLine(to: $0) }
                }
                .stroke(tint, style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
            }
        }
    }

    private static func points(for samples: [Double], in size: CGSize) -> [CGPoint] {
        guard samples.count > 1, let high = samples.max(), let low = samples.min() else { return [] }
        let floor = min(low, 0)
        let span = max(high - floor, .leastNonzeroMagnitude)
        let step = size.width / CGFloat(samples.count - 1)
        return samples.enumerated().map { index, value in
            CGPoint(x: CGFloat(index) * step, y: size.height * (1 - CGFloat((value - floor) / span)))
        }
    }
}

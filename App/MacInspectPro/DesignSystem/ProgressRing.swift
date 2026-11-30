import SwiftUI

/// Circular progress indicator with an arbitrary centre label.
struct ProgressRing<Center: View>: View {
    let fraction: Double
    var tint: Color = .accentColor
    var lineWidth: CGFloat = 10
    var accessibilityTitle: String
    @ViewBuilder var center: Center

    private var clamped: Double { min(max(fraction, 0), 1) }

    var body: some View {
        ZStack {
            Circle()
                .stroke(Color.primary.opacity(0.08), lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: clamped)
                .stroke(tint, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .animation(.easeInOut(duration: 0.4), value: clamped)
            center
        }
        .padding(lineWidth / 2)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityTitle)
        .accessibilityValue("\(Int((clamped * 100).rounded())) percent")
    }
}

/// Horizontal fill bar for capacities, health and cycle counts.
struct MeterBar: View {
    let fraction: Double
    var tint: Color = .accentColor
    var height: CGFloat = 8
    var accessibilityTitle: String

    private var clamped: Double { min(max(fraction, 0), 1) }

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.primary.opacity(0.08))
                Capsule()
                    .fill(tint)
                    .frame(width: max(proxy.size.width * clamped, clamped > 0 ? height : 0))
                    .animation(.easeInOut(duration: 0.3), value: clamped)
            }
        }
        .frame(height: height)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityTitle)
        .accessibilityValue("\(Int((clamped * 100).rounded())) percent")
    }
}

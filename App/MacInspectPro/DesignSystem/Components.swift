import SwiftUI
import MacInspectKit

enum Spacing {
    static let xs: CGFloat = 4
    static let sm: CGFloat = 8
    static let md: CGFloat = 12
    static let lg: CGFloat = 16
    static let xl: CGFloat = 24
    static let xxl: CGFloat = 32
}

enum Radius {
    static let card: CGFloat = 12
    static let control: CGFloat = 8
}

extension TestStatus {
    var tint: Color {
        switch self {
        case .pass: .green
        case .warning: .orange
        case .fail: .red
        case .notTested: .secondary
        case .unknown: .yellow
        case .notSupported: .gray
        }
    }

    var symbol: String {
        switch self {
        case .pass: "checkmark.circle.fill"
        case .warning: "exclamationmark.triangle.fill"
        case .fail: "xmark.octagon.fill"
        case .notTested: "circle.dashed"
        case .unknown: "questionmark.circle.fill"
        case .notSupported: "minus.circle"
        }
    }
}

struct StatusBadge: View {
    let status: TestStatus
    var compact = false

    var body: some View {
        HStack(spacing: Spacing.xs) {
            Image(systemName: status.symbol)
            if !compact {
                Text(status.label)
                    .font(.system(size: 10, weight: .bold, design: .rounded))
                    .tracking(0.4)
            }
        }
        .foregroundColor(status.tint)
        .padding(.horizontal, compact ? 0 : Spacing.sm)
        .padding(.vertical, compact ? 0 : 3)
        .background(compact ? Color.clear : status.tint.opacity(0.12), in: Capsule())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(status.label)
    }
}

/// Standard surface for diagnostic content.
struct InspectorCard<Content: View>: View {
    var title: String?
    var systemImage: String?
    var status: TestStatus?
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.md) {
            if title != nil || status != nil {
                HStack(spacing: Spacing.sm) {
                    if let systemImage {
                        Image(systemName: systemImage).foregroundColor(.accentColor)
                    }
                    if let title {
                        Text(title).font(.headline)
                    }
                    Spacer(minLength: Spacing.sm)
                    if let status { StatusBadge(status: status) }
                }
            }
            content
        }
        .padding(Spacing.lg)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.08))
        )
    }
}

/// Persistent label shown wherever demo data is visible.
struct SimulatedDataBanner: View {
    var body: some View {
        Label("SIMULATED DATA — Demo Mode. These results do not describe this Mac.", systemImage: "theatermasks")
            .font(.system(size: 11, weight: .semibold))
            .foregroundColor(.white)
            .padding(.horizontal, Spacing.md)
            .padding(.vertical, Spacing.xs + 2)
            .frame(maxWidth: .infinity)
            .background(Color.purple)
            .accessibilityAddTraits(.isHeader)
    }
}

struct EvidenceRow: View {
    let label: String
    let value: String

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(label).foregroundColor(.secondary)
            Spacer(minLength: Spacing.lg)
            Text(value)
                .multilineTextAlignment(.trailing)
                .textSelection(.enabled)
        }
        .font(.callout)
    }
}

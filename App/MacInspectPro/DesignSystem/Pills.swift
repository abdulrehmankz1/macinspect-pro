import SwiftUI
import MacInspectKit

extension PurchaseRecommendation {
    var uiTint: Color {
        switch self {
        case .goodToConsider: .green
        case .buyAfterVerification: .blue
        case .negotiatePrice: .orange
        case .doNotBuyYet: .red
        }
    }

    var uiSymbol: String {
        switch self {
        case .goodToConsider: "hand.thumbsup.fill"
        case .buyAfterVerification: "checklist"
        case .negotiatePrice: "tag.fill"
        case .doNotBuyYet: "hand.raised.fill"
        }
    }
}

/// Coloured capsule showing the purchase recommendation.
struct RecommendationPill: View {
    let recommendation: PurchaseRecommendation
    var large = false

    var body: some View {
        Label(recommendation.label, systemImage: recommendation.uiSymbol)
            .font(.system(size: large ? 15 : 11, weight: .bold, design: .rounded))
            .foregroundColor(recommendation.uiTint)
            .padding(.horizontal, large ? Spacing.lg : Spacing.md)
            .padding(.vertical, large ? Spacing.sm : Spacing.xs)
            .background(recommendation.uiTint.opacity(0.14), in: Capsule())
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Recommendation: \(recommendation.label)")
    }
}

/// Compact uppercase tag (SIMULATED, CRITICAL, MANUAL…).
struct TagLabel: View {
    let text: String
    var tint: Color = .secondary

    var body: some View {
        Text(text.uppercased())
            .font(.system(size: 9, weight: .bold, design: .rounded))
            .tracking(0.5)
            .foregroundColor(tint)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(tint.opacity(0.12), in: RoundedRectangle(cornerRadius: 4, style: .continuous))
    }

    static var simulated: TagLabel { TagLabel(text: "Simulated", tint: .purple) }
    static var critical: TagLabel { TagLabel(text: "Critical", tint: .red) }
}

/// Progress badge for guided steps.
struct StepStateBadge: View {
    let state: StepState

    var body: some View {
        Label(state.label, systemImage: state.symbol)
            .font(.system(size: 11, weight: .semibold))
            .foregroundColor(state.tint)
            .padding(.horizontal, Spacing.sm)
            .padding(.vertical, 3)
            .background(state.tint.opacity(0.12), in: Capsule())
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Step status: \(state.label)")
    }
}

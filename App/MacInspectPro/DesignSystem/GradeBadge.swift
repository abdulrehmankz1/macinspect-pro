import SwiftUI
import MacInspectKit

extension InspectionGrade {
    /// A+/A green, B blue, C/D orange, F red, Incomplete gray (matches the PDF report).
    var uiTint: Color {
        switch self {
        case .aPlus, .a: .green
        case .b: .blue
        case .c, .d: .orange
        case .f: .red
        case .incomplete: .gray
        }
    }
}

/// Rounded square showing the buyer-facing grade letter.
struct GradeBadge: View {
    let grade: InspectionGrade
    var size: CGFloat = 64

    private var fontSize: CGFloat {
        switch grade {
        case .incomplete: size * 0.17
        case .aPlus: size * 0.44
        default: size * 0.52
        }
    }

    var body: some View {
        Text(grade.label)
            .font(.system(size: fontSize, weight: .heavy, design: .rounded))
            .foregroundColor(.white)
            .lineLimit(1)
            .minimumScaleFactor(0.5)
            .padding(.horizontal, size * 0.08)
            .frame(width: size, height: size)
            .background(grade.uiTint, in: RoundedRectangle(cornerRadius: size * 0.22, style: .continuous))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Grade: \(grade.label)")
    }
}

/// Grade badge with the plain-language buyer verdict and the reasons the grade was capped.
struct GradeVerdictView: View {
    let assessment: PurchaseAssessment
    var badgeSize: CGFloat = 64

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            HStack(alignment: .top, spacing: Spacing.md) {
                GradeBadge(grade: assessment.grade, size: badgeSize)
                    .animation(.easeInOut(duration: 0.2), value: assessment.grade)
                VStack(alignment: .leading, spacing: Spacing.xs) {
                    Text("Grade")
                        .font(.caption.weight(.semibold))
                        .foregroundColor(.secondary)
                    Text(assessment.buyerVerdict)
                        .font(.callout.weight(.medium))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            if !assessment.gradeCapReasons.isEmpty {
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(assessment.gradeCapReasons, id: \.self) { reason in
                        Text("• \(reason)")
                            .font(.caption)
                            .foregroundColor(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
        .accessibilityElement(children: .combine)
    }
}

import SwiftUI
import MacInspectKit

/// Full explanation of a single result: evidence, limitations, advice and provenance.
struct ResultDetailView: View {
    @EnvironmentObject private var store: InspectionStore
    let result: CheckResult

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.md) {
            Text(result.summary)
                .font(.callout)
                .fixedSize(horizontal: false, vertical: true)

            if !result.evidence.isEmpty {
                VStack(alignment: .leading, spacing: Spacing.xs) {
                    SectionTitle(text: "Evidence")
                    ForEach(result.evidence.indices, id: \.self) { index in
                        let evidence = result.evidence[index]
                        EvidenceRow(label: evidence.label, value: Redaction.display(evidence, privacy: store.serialPrivacy))
                    }
                }
                .padding(Spacing.md)
                .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: Radius.control, style: .continuous))
            }

            if !result.limitations.isEmpty {
                VStack(alignment: .leading, spacing: Spacing.xs) {
                    SectionTitle(text: "Limitations", systemImage: "info.circle")
                    ForEach(result.limitations, id: \.self) { limitation in
                        Text("• \(limitation)")
                            .font(.callout)
                            .foregroundColor(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }

            if let recommendation = result.recommendation {
                Label(recommendation, systemImage: "lightbulb")
                    .font(.callout)
                    .padding(Spacing.md)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.accentColor.opacity(0.08), in: RoundedRectangle(cornerRadius: Radius.control, style: .continuous))
                    .fixedSize(horizontal: false, vertical: true)
            }

            HStack(spacing: Spacing.sm) {
                Label(result.source.uiTitle, systemImage: result.source.uiSymbol)
                Text("·")
                Text(Format.timestamp(result.timestamp))
                if result.isSimulated { TagLabel.simulated }
            }
            .font(.caption)
            .foregroundColor(.secondary)
        }
    }
}

import SwiftUI
import MacInspectKit

/// Prominent warning listing critical checks that have not passed.
struct CriticalSecurityCallout: View {
    @EnvironmentObject private var store: InspectionStore
    let concerns: [CheckResult]

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.md) {
            HStack(spacing: Spacing.sm) {
                Image(systemName: "exclamationmark.shield.fill")
                    .font(.system(size: 20))
                    .foregroundColor(.red)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Critical checks need attention before you pay")
                        .font(.headline)
                    Text("Ownership locks, device management or data-loss risks have not been cleared or could not be read.")
                        .font(.callout)
                        .foregroundColor(.secondary)
                }
                Spacer()
                Button("Review Security") { store.selection = .security }
                    .controlSize(.large)
            }
            VStack(alignment: .leading, spacing: Spacing.xs) {
                ForEach(concerns.prefix(5)) { concern in
                    HStack(spacing: Spacing.sm) {
                        StatusBadge(status: concern.status, compact: true)
                        Text(concern.title).font(.callout.weight(.medium))
                        Text("— \(concern.summary)")
                            .font(.callout)
                            .foregroundColor(.secondary)
                            .lineLimit(1)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
        }
        .padding(Spacing.lg)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.red.opacity(0.08), in: RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
                .strokeBorder(Color.red.opacity(0.35))
        )
    }
}

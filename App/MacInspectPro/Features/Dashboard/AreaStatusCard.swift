import SwiftUI
import MacInspectKit

/// Grid card for one sidebar section; tapping opens it.
struct AreaStatusCard: View {
    @EnvironmentObject private var store: InspectionStore
    let item: SidebarItem
    let conditions: [AreaCondition]

    @State private var isHovering = false

    var body: some View {
        let status = store.status(for: item)
        let progress = store.progress(for: item)
        Button {
            store.selection = item
        } label: {
            VStack(alignment: .leading, spacing: Spacing.sm) {
                HStack {
                    Image(systemName: item.systemImage)
                        .font(.system(size: 16, weight: .medium))
                        .foregroundColor(.accentColor)
                    Spacer()
                    StatusBadge(status: status)
                }
                Text(item.title)
                    .font(.headline)
                Text(headline ?? "\(progress.completed) of \(progress.total) checks complete")
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                MeterBar(fraction: progress.fraction, tint: status == .notTested ? .accentColor : status.tint, height: 4, accessibilityTitle: "\(item.title) progress")
            }
            .padding(Spacing.lg)
            .frame(maxWidth: .infinity, minHeight: 132, alignment: .topLeading)
            .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
                    .strokeBorder(isHovering ? Color.accentColor.opacity(0.5) : Color.primary.opacity(0.08))
            )
            .contentShape(RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            withAnimation(.easeInOut(duration: 0.15)) { isHovering = hovering }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(item.title), \(status.label), \(progress.completed) of \(progress.total) checks complete")
        .accessibilityAddTraits(.isButton)
    }

    private var headline: String? {
        let matching = conditions.filter { item.areas.contains($0.area) && !$0.headline.isEmpty }
        return matching.isEmpty ? nil : matching.map(\.headline).joined(separator: " ")
    }
}

import SwiftUI
import MacInspectKit

/// Card listing every result for one or more areas; rows expand into `ResultDetailView`.
struct ResultListView: View {
    @EnvironmentObject private var store: InspectionStore
    @State private var expanded: Set<String> = []

    let areas: [InspectionArea]
    let sources: Set<ResultSource>?
    let title: String

    init(area: InspectionArea, sources: Set<ResultSource>? = nil, title: String? = nil) {
        self.init(areas: [area], sources: sources, title: title ?? "\(area.title) Results")
    }

    init(areas: [InspectionArea], sources: Set<ResultSource>? = nil, title: String = "Results") {
        self.areas = areas
        self.sources = sources
        self.title = title
    }

    var body: some View {
        let items = store.checks(in: areas, sources: sources)
        InspectorCard(title: title, systemImage: "list.bullet.rectangle", status: items.isEmpty ? nil : items.rolledUpStatus) {
            if items.isEmpty {
                emptyContent
            } else {
                VStack(spacing: 0) {
                    ForEach(items) { result in
                        row(for: result, isLast: result.id == items.last?.id)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func row(for result: CheckResult, isLast: Bool) -> some View {
        let isExpanded = expanded.contains(result.id)
        VStack(alignment: .leading, spacing: 0) {
            ResultRow(result: result, isExpanded: isExpanded) {
                withAnimation(.easeInOut(duration: 0.2)) { toggle(result.id) }
            }
            if isExpanded {
                ResultDetailView(result: result)
                    .padding(.leading, 30)
                    .padding(.bottom, Spacing.md)
                    .transition(.opacity)
            }
            if !isLast { Divider() }
        }
    }

    private func toggle(_ id: String) {
        if expanded.contains(id) {
            expanded.remove(id)
        } else {
            expanded.insert(id)
        }
    }

    private var emptyContent: some View {
        HStack(spacing: Spacing.md) {
            Image(systemName: "tray")
                .foregroundColor(.secondary)
            Text(store.hasInspectionData ? "No results for this section yet." : "Run automatic diagnostics to populate this section.")
                .font(.callout)
                .foregroundColor(.secondary)
            Spacer()
            if !store.hasInspectionData {
                Button("Run Diagnostics") { store.runAutomaticDiagnostics() }
                    .disabled(store.isCollecting)
            }
        }
    }
}

/// One tappable line summarising a result.
struct ResultRow: View {
    let result: CheckResult
    let isExpanded: Bool
    let toggle: () -> Void

    var body: some View {
        Button(action: toggle) {
            HStack(alignment: .center, spacing: Spacing.md) {
                Image(systemName: result.status.symbol)
                    .foregroundColor(result.status.tint)
                    .frame(width: 18)
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: Spacing.xs) {
                        Text(result.title)
                            .font(.body.weight(.medium))
                        if result.isCritical { TagLabel.critical }
                        if result.source != .automatic { TagLabel(text: result.source.uiTitle) }
                        if result.isSimulated { TagLabel.simulated }
                    }
                    Text(result.summary)
                        .font(.callout)
                        .foregroundColor(.secondary)
                        .lineLimit(isExpanded ? nil : 1)
                }
                Spacer(minLength: Spacing.sm)
                StatusBadge(status: result.status)
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundColor(.secondary)
                    .rotationEffect(.degrees(isExpanded ? 90 : 0))
            }
            .padding(.vertical, Spacing.sm)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(result.title), \(result.status.label)\(result.isSimulated ? ", simulated" : "")")
        .accessibilityHint(isExpanded ? "Hides details" : "Shows details")
        .accessibilityAddTraits(.isButton)
    }
}

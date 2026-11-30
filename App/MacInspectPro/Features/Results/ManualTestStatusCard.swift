import SwiftUI
import MacInspectKit

/// Lists the applicable manual tests for some areas with their recorded verdicts.
struct ManualTestStatusCard: View {
    @EnvironmentObject private var store: InspectionStore
    let areas: [InspectionArea]
    var title = "Physical Tests"
    var actionTitle = "Open Interactive Tests"
    let openTests: () -> Void

    var body: some View {
        let tests = store.manualTests(in: areas)
        let placeholders = tests.map { store.result(for: $0) ?? ManualResultFactory.make($0, status: .notTested) }
        InspectorCard(title: title, systemImage: "hand.tap", status: tests.isEmpty ? nil : placeholders.rolledUpStatus) {
            if tests.isEmpty {
                Text("No physical tests apply to this model.")
                    .font(.callout)
                    .foregroundColor(.secondary)
            } else {
                ForEach(tests) { test in
                    let status = store.result(for: test)?.status ?? .notTested
                    HStack(spacing: Spacing.md) {
                        Image(systemName: status.symbol)
                            .foregroundColor(status.tint)
                            .frame(width: 18)
                        Text(test.title)
                        Spacer()
                        StatusBadge(status: status)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            Button(actionTitle, action: openTests)
                .buttonStyle(.borderedProminent)
        }
    }
}

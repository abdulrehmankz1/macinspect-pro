import SwiftUI
import MacInspectKit

/// Step 4: every applicable manual test grouped by interactive suite.
struct GuidedManualTestList: View {
    @EnvironmentObject private var store: InspectionStore
    let openSuite: (InteractiveSuite) -> Void

    var body: some View {
        let tests = store.applicableManualTests
        VStack(alignment: .leading, spacing: Spacing.md) {
            Text("\(tests.count - store.pendingManualTests.count) of \(tests.count) physical tests recorded")
                .font(.callout)
                .foregroundColor(.secondary)
            ForEach(InteractiveSuite.allCases) { suite in
                let suiteTests = tests.filter { InteractiveSuite(test: $0) == suite }
                if !suiteTests.isEmpty {
                    InspectorCard(title: suite.title, systemImage: suite.systemImage, status: suiteStatus(suiteTests)) {
                        ForEach(suiteTests) { test in
                            testRow(test, suite: suite)
                        }
                        Button("Open \(suite.title)") { openSuite(suite) }
                            .buttonStyle(.borderedProminent)
                    }
                }
            }
        }
    }

    private func testRow(_ test: ManualTestID, suite: InteractiveSuite) -> some View {
        let status = store.result(for: test)?.status ?? .notTested
        return HStack(spacing: Spacing.md) {
            Image(systemName: status.symbol)
                .foregroundColor(status.tint)
                .frame(width: 18)
            Text(test.title)
            Spacer()
            StatusBadge(status: status)
            Button("Open") { openSuite(suite) }
                .buttonStyle(.borderless)
                .accessibilityLabel("Open \(test.title)")
        }
        .padding(.vertical, 2)
    }

    private func suiteStatus(_ tests: [ManualTestID]) -> TestStatus {
        tests.map { store.result(for: $0) ?? ManualResultFactory.make($0, status: .notTested) }.rolledUpStatus
    }
}

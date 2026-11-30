import SwiftUI
import MacInspectKit

/// Progress ring, recommendation, grade and tappable issue counters.
struct InspectionSummaryCard: View {
    @EnvironmentObject private var store: InspectionStore
    let assessment: PurchaseAssessment

    var body: some View {
        let progress = store.progress
        InspectorCard(title: "Progress", systemImage: "chart.pie") {
            VStack(alignment: .leading, spacing: Spacing.lg) {
                HStack {
                    Spacer()
                    ProgressRing(fraction: progress.fraction, accessibilityTitle: "Inspection progress") {
                        VStack(spacing: 0) {
                            Text("\(Int((progress.fraction * 100).rounded()))%")
                                .font(.system(size: 24, weight: .bold, design: .rounded))
                                .monospacedDigit()
                            Text("\(progress.completed) of \(progress.total) checks")
                                .font(.caption2)
                                .foregroundColor(.secondary)
                        }
                    }
                    .frame(width: 128, height: 128)
                    Spacer()
                }
                HStack {
                    Spacer()
                    RecommendationPill(recommendation: assessment.recommendation)
                    Spacer()
                }
                GradeVerdictView(assessment: assessment, badgeSize: 52)
                VStack(spacing: Spacing.sm) {
                    CounterTile(title: "Failures", count: assessment.failures.count, systemImage: TestStatus.fail.symbol, tint: .red) {
                        store.selection = .report
                    }
                    CounterTile(title: "Warnings", count: assessment.warnings.count, systemImage: TestStatus.warning.symbol, tint: .orange) {
                        store.selection = .report
                    }
                    CounterTile(title: "Unknown readings", count: store.unknownReadings.count, systemImage: TestStatus.unknown.symbol, tint: TestStatus.unknown.tint) {
                        store.selection = .report
                    }
                    CounterTile(title: "Pending manual tests", count: store.pendingManualTests.count, systemImage: "hand.tap", tint: .accentColor) {
                        store.openGuidedStep(.physicalTests)
                    }
                }
            }
        }
    }
}

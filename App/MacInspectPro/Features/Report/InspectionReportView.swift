import SwiftUI
import MacInspectKit

struct InspectionReportView: View {
    @EnvironmentObject private var store: InspectionStore

    var body: some View {
        ScreenScaffold(title: "Inspection Report", subtitle: "Preview of the PDF report. Export or share it; nothing is uploaded by the app.") {
            if store.hasInspectionData {
                let assessment = store.assessment
                HStack(alignment: .top, spacing: Spacing.lg) {
                    recommendationCard(assessment)
                    exportCard
                        .frame(width: 320)
                }
                conditionsCard(assessment)
                issueCard("Critical Issues", systemImage: "exclamationmark.shield", items: assessment.criticalIssues, empty: "No critical issues recorded.")
                issueCard("Failures", systemImage: TestStatus.fail.symbol, items: assessment.failures, empty: "No failures recorded.")
                issueCard("Warnings", systemImage: TestStatus.warning.symbol, items: assessment.warnings, empty: "No warnings recorded.")
                issueCard("Unknown Readings", systemImage: TestStatus.unknown.symbol, items: store.unknownReadings, empty: "Every supported reading was read.")
                outstandingCard(assessment.outstandingChecks)
                statusLegendCard
            } else {
                EmptyStateView(
                    systemImage: "doc.text.magnifyingglass",
                    title: "No inspection yet",
                    message: "Run automatic diagnostics and the physical tests, then return here to preview and export the report.",
                    actionTitle: "Start Inspection",
                    action: { store.runAutomaticDiagnostics() }
                )
            }
        }
    }

    private func recommendationCard(_ assessment: PurchaseAssessment) -> some View {
        InspectorCard(title: "Recommendation", systemImage: "checkmark.seal") {
            RecommendationPill(recommendation: assessment.recommendation, large: true)
                .animation(.easeInOut(duration: 0.2), value: assessment.recommendation)
            GradeVerdictView(assessment: assessment, badgeSize: 72)
            if assessment.basedOnSimulatedData {
                Label("Based on simulated demo data. This does not describe any real Mac.", systemImage: "theatermasks")
                    .font(.callout)
                    .foregroundColor(.purple)
            }
            VStack(alignment: .leading, spacing: Spacing.xs) {
                ForEach(assessment.rationale, id: \.self) { reason in
                    Text("• \(reason)")
                        .font(.callout)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Divider()
            HStack(spacing: Spacing.xl) {
                MetricTile(title: "Score (informational)", value: "\(assessment.score) / 100", systemImage: "number")
                MetricTile(
                    title: "Ownership & security",
                    value: assessment.securityVerified ? "No local red flags" : "Verification required",
                    systemImage: assessment.securityVerified ? "lock.fill" : "lock.open",
                    tint: assessment.securityVerified ? .green : .orange
                )
            }
            Text("The recommendation is rule-based; the score is a summary only and never decides it. The grade starts from the score and is capped by critical issues, unconfirmed ownership, incomplete coverage and the recommendation. It summarizes what was found and is not a guarantee.")
                .font(.caption)
                .foregroundColor(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var exportCard: some View {
        InspectorCard(title: "Export", systemImage: "square.and.arrow.up") {
            VStack(alignment: .leading, spacing: Spacing.xs) {
                Text("Inspector name").font(.caption).foregroundColor(.secondary)
                TextField("Inspector name", text: $store.inspectorName, prompt: Text("Optional"))
                    .textFieldStyle(.roundedBorder)
                    .labelsHidden()
            }
            VStack(alignment: .leading, spacing: Spacing.xs) {
                Text("Serial number in report").font(.caption).foregroundColor(.secondary)
                Picker("Serial number in report", selection: $store.serialPrivacy) {
                    ForEach(SerialPrivacy.allCases, id: \.self) { option in
                        Text(option.title).tag(option)
                    }
                }
                .labelsHidden()
                Text("Preview: \(Redaction.apply(store.snapshot?.hardware.serialNumber, privacy: store.serialPrivacy))")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
            EvidenceRow(label: "Inspection date", value: store.inspectionDate.map { Format.timestamp($0) } ?? "Not collected")
            if let exported = store.lastExportDate {
                EvidenceRow(label: "Last exported", value: Format.timestamp(exported))
            }
            HStack {
                Button {
                    store.exportPDF()
                } label: {
                    Label("Export PDF…", systemImage: "doc.richtext")
                }
                .buttonStyle(.borderedProminent)
                .disabled(!store.canExport)
                ShareReportButton()
            }
        }
    }

    private func conditionsCard(_ assessment: PurchaseAssessment) -> some View {
        InspectorCard(title: "Area Conditions", systemImage: "square.grid.2x2") {
            ForEach(assessment.conditions) { condition in
                HStack(spacing: Spacing.md) {
                    Image(systemName: condition.area.systemImage)
                        .foregroundColor(.accentColor)
                        .frame(width: 20)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(condition.area.title).font(.callout.weight(.medium))
                        Text(condition.headline)
                            .font(.caption)
                            .foregroundColor(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer()
                    Text("\(condition.completedChecks)/\(condition.totalChecks)")
                        .font(.caption.monospacedDigit())
                        .foregroundColor(.secondary)
                    StatusBadge(status: condition.status)
                }
                .accessibilityElement(children: .combine)
            }
        }
    }

    private func issueCard(_ title: String, systemImage: String, items: [CheckResult], empty: String) -> some View {
        InspectorCard(title: "\(title) (\(items.count))", systemImage: systemImage) {
            if items.isEmpty {
                Text(empty).font(.callout).foregroundColor(.secondary)
            } else {
                ForEach(items) { item in
                    HStack(alignment: .firstTextBaseline, spacing: Spacing.sm) {
                        StatusBadge(status: item.status, compact: true)
                        VStack(alignment: .leading, spacing: 1) {
                            HStack(spacing: Spacing.xs) {
                                Text(item.title).font(.callout.weight(.medium))
                                if item.isSimulated { TagLabel.simulated }
                            }
                            Text(item.recommendation ?? item.summary)
                                .font(.caption)
                                .foregroundColor(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer()
                        Button("Show") { store.selection = SidebarItem.section(for: item.area) }
                            .buttonStyle(.borderless)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }

    private var statusLegendCard: some View {
        InspectorCard(title: "Status Legend", systemImage: "info.circle") {
            ForEach(Self.legendOrder, id: \.self) { status in
                HStack(spacing: Spacing.md) {
                    StatusBadge(status: status)
                        .fixedSize()
                        .frame(width: 140, alignment: .leading)
                    Text(Self.legendMeaning(status))
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                }
                .accessibilityElement(children: .combine)
            }
        }
    }

    private static let legendOrder: [TestStatus] = [.pass, .warning, .fail, .unknown, .notTested, .notSupported]

    private static func legendMeaning(_ status: TestStatus) -> String {
        switch status {
        case .pass: "Checked and within expected limits."
        case .warning: "Checked; worth negotiating or verifying further."
        case .fail: "Checked and found a problem."
        case .unknown: "Could not be read on this Mac, although it should be."
        case .notTested: "Not run yet, or skipped by the inspector."
        case .notSupported: "Not present on this model or macOS version."
        }
    }

    private func outstandingCard(_ checks: [String]) -> some View {
        InspectorCard(title: "Outstanding Checks (\(checks.count))", systemImage: "hand.tap") {
            if checks.isEmpty {
                Text("Every applicable check has been recorded.").font(.callout).foregroundColor(.secondary)
            } else {
                ForEach(checks, id: \.self) { check in
                    Text("• \(check)").font(.callout)
                }
                Button("Continue physical tests") { store.openGuidedStep(.physicalTests) }
            }
        }
    }
}

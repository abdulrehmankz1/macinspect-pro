import SwiftUI
import MacInspectKit

/// Explains one guided step, runs or links to its work and offers Skip / Continue.
struct GuidedStepDetailView: View {
    @EnvironmentObject private var store: InspectionStore
    let step: GuidedStep
    let openSuite: (InteractiveSuite) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.lg) {
            InspectorCard {
                VStack(alignment: .leading, spacing: Spacing.md) {
                    HStack(alignment: .firstTextBaseline) {
                        Text("STEP \(step.number) OF \(GuidedStep.allCases.count)")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundColor(.secondary)
                        Spacer()
                        StepStateBadge(state: store.stepState(for: step))
                    }
                    Label(step.title, systemImage: step.systemImage)
                        .font(.title2.weight(.semibold))
                    Text(step.explanation)
                        .foregroundColor(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            stepContent
            footer
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private var stepContent: some View {
        switch step {
        case .detect: detectContent
        case .collectSpecs: specsContent
        case .diagnostics: diagnosticsContent
        case .physicalTests: GuidedManualTestList(openSuite: openSuite)
        case .security: securityContent
        case .report: reportContent
        }
    }

    // MARK: Steps

    @ViewBuilder
    private var detectContent: some View {
        if store.isCollecting {
            CollectionProgressCard()
        } else if let summary = store.deviceSummary {
            InspectorCard(title: "Detected", systemImage: "laptopcomputer") {
                MetricTile(title: "Model", value: summary.modelName, systemImage: "laptopcomputer")
                MetricTile(title: "Identifier", value: Format.text(summary.modelIdentifier), systemImage: "number")
                MetricTile(title: "Chip", value: Format.text(summary.chip), systemImage: "cpu")
                MetricTile(title: "Serial", value: Redaction.apply(summary.serialNumber, privacy: store.serialPrivacy), systemImage: "barcode")
                Button("Collect Again") { store.runAutomaticDiagnostics() }
            }
            if let errors = store.snapshot?.collectionErrors, !errors.isEmpty {
                InspectorCard(title: "Collection notes", systemImage: "info.circle") {
                    ForEach(errors, id: \.self) { error in
                        Text("• \(error)").font(.callout).foregroundColor(.secondary)
                    }
                }
            }
        } else {
            actionCard(
                message: store.isDemoMode
                    ? "Loads the simulated \(store.selectedDemoProfile?.title ?? "demo") profile. No real hardware is read."
                    : "Reads facts from this Mac using read-only system tools. Nothing leaves this Mac.",
                buttonTitle: "Detect This Mac"
            ) { store.runAutomaticDiagnostics() }
        }
    }

    @ViewBuilder
    private var specsContent: some View {
        if let snapshot = store.snapshot {
            SpecComparisonCard(hardware: snapshot.hardware, spec: store.modelSpec)
        } else {
            actionCard(message: "Specs are collected together with detection.", buttonTitle: "Detect This Mac") {
                store.runAutomaticDiagnostics()
            }
        }
    }

    @ViewBuilder
    private var diagnosticsContent: some View {
        if store.snapshot == nil && !store.isCollecting {
            actionCard(message: "Collects battery, SSD, display, ports, thermal and security facts.", buttonTitle: "Run Automatic Diagnostics") {
                store.runAutomaticDiagnostics()
            }
        } else {
            InspectorCard(title: "Automatic results", systemImage: "stethoscope") {
                ForEach(SidebarItem.inspectionSections) { item in
                    areaRow(item)
                }
            }
            InspectorCard(title: "Optional benchmarks", systemImage: "speedometer") {
                Text("Benchmarks confirm the chip performs as expected and stays stable under load. They take about \(Int(store.benchmarkDurationSeconds)) seconds each.")
                    .font(.callout)
                    .foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                if store.isBenchmarking {
                    BenchmarkActivityView()
                } else {
                    HStack {
                        Button("Run All Benchmarks") { store.runAllBenchmarks() }
                            .disabled(store.isCollecting)
                        Button("Open Performance") { store.selection = .performance }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var securityContent: some View {
        OwnershipVerificationCard()
        ResultListView(area: .security)
    }

    @ViewBuilder
    private var reportContent: some View {
        let assessment = store.assessment
        InspectorCard(title: "Recommendation", systemImage: "doc.richtext") {
            RecommendationPill(recommendation: assessment.recommendation, large: true)
            if let reason = assessment.rationale.first {
                Text(reason).font(.callout).fixedSize(horizontal: false, vertical: true)
            }
            if !assessment.outstandingChecks.isEmpty {
                Text("\(assessment.outstandingChecks.count) checks are still outstanding; the report will list them.")
                    .font(.callout)
                    .foregroundColor(.orange)
            }
            HStack {
                Button("Export PDF…") { store.exportPDF() }
                    .buttonStyle(.borderedProminent)
                    .disabled(!store.canExport)
                ShareReportButton()
                Button("Open Report Preview") { store.selection = .report }
            }
        }
    }

    // MARK: Building blocks

    private func areaRow(_ item: SidebarItem) -> some View {
        HStack(spacing: Spacing.md) {
            Image(systemName: item.systemImage)
                .foregroundColor(.accentColor)
                .frame(width: 20)
            Text(item.title)
            Spacer()
            StatusBadge(status: store.status(for: item))
            Button("Open") { store.selection = item }
                .buttonStyle(.borderless)
        }
        .padding(.vertical, 2)
    }

    private func actionCard(message: String, buttonTitle: String, action: @escaping () -> Void) -> some View {
        InspectorCard {
            HStack(spacing: Spacing.lg) {
                Text(message)
                    .foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer()
                Button(buttonTitle, action: action)
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    .disabled(store.isCollecting)
            }
        }
    }

    private var footer: some View {
        HStack {
            if let previous = step.previous {
                Button {
                    store.guidedStep = previous
                } label: {
                    Label("Back", systemImage: "chevron.left")
                }
            }
            Spacer()
            if let next = step.next {
                Button("Skip for now") { store.skipGuidedStep(step) }
                    .help("Mark this step as skipped; you can return to it at any time.")
                Button("Continue") { store.guidedStep = next }
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut(.defaultAction)
            } else {
                Button("Skip for now") { store.skipGuidedStep(step) }
                Button("Finish") { store.selection = .dashboard }
                    .buttonStyle(.borderedProminent)
            }
        }
    }
}

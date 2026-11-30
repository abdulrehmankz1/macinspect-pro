import SwiftUI
import MacInspectKit

/// Overview of the inspected Mac, progress, recommendation and per-area status.
struct DashboardView: View {
    @EnvironmentObject private var store: InspectionStore

    var body: some View {
        ScreenScaffold(title: "Dashboard", subtitle: subtitle) {
            if store.hasInspectionData || store.isCollecting {
                content
            } else {
                emptyState
            }
        }
    }

    private var subtitle: String {
        guard let date = store.inspectionDate else { return "Pre-purchase inspection overview." }
        return "Last collected \(Format.timestamp(date))."
    }

    @ViewBuilder
    private var content: some View {
        let assessment = store.assessment
        if store.isCollecting {
            CollectionProgressCard()
                .transition(.opacity)
        } else if store.isRunningStartTest && store.isBenchmarking {
            StartTestBenchmarkCard()
                .transition(.opacity)
        }
        if !store.criticalConcerns.isEmpty {
            CriticalSecurityCallout(concerns: store.criticalConcerns)
        }
        HStack(alignment: .top, spacing: Spacing.lg) {
            if let summary = store.deviceSummary {
                DashboardHeroCard(summary: summary)
            } else {
                InspectorCard(title: "Detecting this Mac…", systemImage: "laptopcomputer") {
                    Text("Hardware details appear here once collection finishes.")
                        .foregroundColor(.secondary)
                }
            }
            InspectionSummaryCard(assessment: assessment)
                .frame(width: 300)
        }
        VStack(alignment: .leading, spacing: Spacing.md) {
            SectionTitle(text: "Areas")
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 220), spacing: Spacing.md)], spacing: Spacing.md) {
                ForEach(SidebarItem.inspectionSections) { item in
                    AreaStatusCard(item: item, conditions: assessment.conditions)
                }
            }
        }
    }

    private var emptyState: some View {
        VStack(spacing: Spacing.lg) {
            EmptyStateView(
                systemImage: "laptopcomputer.and.iphone",
                title: "Inspect a MacBook before you buy",
                message: "Collect hardware, battery, SSD and security facts from this Mac, then confirm the physical checks yourself. Everything runs locally; nothing is uploaded.",
                actionTitle: "Start Test",
                action: { store.startTest() }
            )
            if !store.isDemoMode {
                Toggle(isOn: $store.startTestIncludesBenchmarks) {
                    Text("Also run performance tests (about \(Int(store.benchmarkDurationSeconds) * BenchmarkKind.allCases.count) s)")
                        .font(.callout)
                }
                .toggleStyle(.checkbox)
            }
            Text("Automatic checks run first. Hands-on tests for the screen, keys, speakers and ports open next.")
                .font(.caption)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 440)
            Button("Open Guided Inspection") { store.selection = .guided }
                .buttonStyle(.link)
            if store.isDemoMode {
                Text("Demo Mode is on: the inspection will use the \(store.selectedDemoProfile?.title ?? "selected") profile.")
                    .font(.caption)
                    .foregroundColor(.purple)
            }
        }
        .padding(.top, Spacing.xxl)
    }
}

/// Progress of the benchmarks that "Start Test" runs after diagnostics.
struct StartTestBenchmarkCard: View {
    @EnvironmentObject private var store: InspectionStore

    var body: some View {
        InspectorCard(title: "Running performance tests", systemImage: "speedometer") {
            VStack(alignment: .leading, spacing: Spacing.sm) {
                Text(store.runningBenchmark.map { "\($0.title) — \(remainingText)" } ?? "Preparing…")
                    .font(.callout)
                    .foregroundColor(.secondary)
                ProgressView(value: store.benchmarkProgress)
                HStack {
                    Text("Hands-on tests open automatically when this finishes.")
                        .font(.caption)
                        .foregroundColor(.secondary)
                    Spacer()
                    Button("Skip Performance Tests") { store.cancelBenchmarks() }
                }
            }
        }
    }

    private var remainingText: String {
        let left = store.queuedBenchmarks.count
        return left == 1 ? "last test" : "\(left) tests left"
    }
}

/// Live log shown while the snapshot is being collected.
struct CollectionProgressCard: View {
    @EnvironmentObject private var store: InspectionStore

    var body: some View {
        InspectorCard(title: store.isDemoMode ? "Loading simulated profile" : "Collecting diagnostics", systemImage: "waveform.path.ecg") {
            HStack(spacing: Spacing.md) {
                ProgressView()
                    .controlSize(.small)
                Text(store.collectionLog.last ?? "Starting…")
                    .font(.callout)
                    .foregroundColor(.secondary)
                    .lineLimit(1)
                    .animation(.easeInOut(duration: 0.2), value: store.collectionLog.count)
                Spacer()
            }
            .accessibilityElement(children: .combine)
        }
    }
}

import SwiftUI
import MacInspectKit

extension BenchmarkKind {
    var uiSymbol: String {
        switch self {
        case .cpuSingleCore: "cpu"
        case .cpuMultiCore: "square.grid.3x3.fill"
        case .memoryBandwidth: "memorychip"
        case .diskWrite: "square.and.arrow.down"
        case .diskRead: "square.and.arrow.up"
        case .gpuMetal: "cube.transparent"
        case .stability: "waveform.path.ecg"
        }
    }
}

extension ThermalLevel {
    var uiTitle: String { rawValue.capitalized }

    var uiTint: Color {
        switch self {
        case .nominal: .green
        case .fair: .yellow
        case .serious: .orange
        case .critical: .red
        case .unknown: .secondary
        }
    }
}

/// Progress for the running benchmark with a Cancel button.
struct BenchmarkActivityView: View {
    @EnvironmentObject private var store: InspectionStore

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            HStack {
                Text(store.runningBenchmark.map { "Running \($0.title)…" } ?? "Preparing…")
                    .font(.callout.weight(.medium))
                Spacer()
                if store.queuedBenchmarks.count > 1 {
                    Text("\(store.queuedBenchmarks.count - 1) more queued")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                Button("Cancel", role: .cancel) { store.cancelBenchmarks() }
            }
            ProgressView(value: store.benchmarkProgress)
                .animation(.easeInOut(duration: 0.2), value: store.benchmarkProgress)
                .accessibilityLabel("Benchmark progress")
        }
    }
}

/// Compact value tile for one benchmark.
struct BenchmarkResultSummary: View {
    @EnvironmentObject private var store: InspectionStore
    let kind: BenchmarkKind

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: Spacing.xs) {
                Text(kind.title).font(.caption).foregroundColor(.secondary)
                if store.benchmarks[kind]?.isSimulated == true { TagLabel.simulated }
            }
            if let result = store.benchmarks[kind] {
                Text("\(Format.number(result.value)) \(result.unit)")
                    .font(.system(size: 18, weight: .semibold, design: .rounded))
                    .monospacedDigit()
            } else if let error = store.benchmarkErrors[kind] {
                Text(error).font(.caption).foregroundColor(.orange).lineLimit(2)
            } else {
                Text("Not run").font(.callout).foregroundColor(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(Spacing.md)
        .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: Radius.control, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}

/// Full card for one benchmark: result, chart, thermal change, notes and Run button.
struct BenchmarkCard: View {
    @EnvironmentObject private var store: InspectionStore
    let kind: BenchmarkKind

    var body: some View {
        let result = store.benchmarks[kind]
        InspectorCard(title: kind.title, systemImage: kind.uiSymbol) {
            if let result {
                HStack(alignment: .firstTextBaseline, spacing: Spacing.xs) {
                    Text(Format.number(result.value))
                        .font(.system(size: 26, weight: .bold, design: .rounded))
                        .monospacedDigit()
                    Text(result.unit).foregroundColor(.secondary)
                    Spacer()
                    if result.isSimulated { TagLabel.simulated }
                }
                SampleChart(samples: result.samples, unit: result.unit)
                HStack(spacing: Spacing.md) {
                    Label("\(Format.number(result.durationSeconds)) s", systemImage: "timer")
                    Label("\(result.thermalStart.uiTitle) → \(result.thermalEnd.uiTitle)", systemImage: "thermometer.medium")
                        .foregroundColor(result.thermalEnd.uiTint)
                }
                .font(.caption)
                .foregroundColor(.secondary)
                ForEach(result.notes, id: \.self) { note in
                    Text(note).font(.caption).foregroundColor(.secondary).fixedSize(horizontal: false, vertical: true)
                }
            } else if let error = store.benchmarkErrors[kind] {
                Label(error, systemImage: "exclamationmark.triangle")
                    .font(.callout)
                    .foregroundColor(.orange)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                Text("Not run yet.")
                    .font(.callout)
                    .foregroundColor(.secondary)
            }
            footer
        }
    }

    private var runTitle: String { store.benchmarks[kind] == nil ? "Run" : "Run Again" }

    @ViewBuilder
    private var footer: some View {
        if store.runningBenchmark == kind {
            ProgressView(value: store.benchmarkProgress)
                .accessibilityLabel("\(kind.title) progress")
        } else if store.queuedBenchmarks.contains(kind) {
            Text("Queued").font(.caption).foregroundColor(.secondary)
        } else {
            Button(runTitle) { store.runBenchmark(kind) }
                .disabled(store.isBenchmarking || store.isCollecting)
        }
    }
}

import SwiftUI
import MacInspectKit

struct PerformanceView: View {
    @EnvironmentObject private var store: InspectionStore

    var body: some View {
        ScreenScaffold(title: "Performance", subtitle: "Time-boxed benchmarks you start yourself. Connect the power adapter for consistent results.") {
            controlsCard
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 320), spacing: Spacing.lg, alignment: .top)], spacing: Spacing.lg) {
                ForEach(BenchmarkKind.allCases) { kind in
                    BenchmarkCard(kind: kind)
                }
            }
            ThermalCard()
            ResultListView(areas: [.performance, .thermal], title: "Performance & Thermal Results")
        }
    }

    private var controlsCard: some View {
        InspectorCard(title: "Benchmark Settings", systemImage: "slider.horizontal.3") {
            HStack(spacing: Spacing.xl) {
                VStack(alignment: .leading, spacing: Spacing.xs) {
                    Text("Duration per test: \(Int(store.benchmarkDurationSeconds)) s")
                        .font(.callout)
                        .monospacedDigit()
                    Slider(value: $store.benchmarkDurationSeconds, in: BenchmarkConfiguration.allowedDuration, step: 1) {
                        Text("Duration")
                    } minimumValueLabel: {
                        Text("3 s").font(.caption)
                    } maximumValueLabel: {
                        Text("60 s").font(.caption)
                    }
                    .labelsHidden()
                    .accessibilityLabel("Benchmark duration")
                    .accessibilityValue("\(Int(store.benchmarkDurationSeconds)) seconds")
                }
                VStack(alignment: .leading, spacing: Spacing.xs) {
                    Text("Disk test file").font(.callout)
                    Picker("Disk test file", selection: $store.diskTestSizeMB) {
                        ForEach(InspectionStore.diskSizeOptionsMB, id: \.self) { size in
                            Text(Format.diskSize(megabytes: size)).tag(size)
                        }
                    }
                    .labelsHidden()
                    .frame(width: 140)
                }
            }
            .disabled(store.isBenchmarking)
            Text("The disk test writes a temporary file and deletes it afterwards. Nothing runs unless you start it, and every test stops after the chosen duration.")
                .font(.caption)
                .foregroundColor(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            if store.isBenchmarking {
                BenchmarkActivityView()
                    .transition(.opacity)
            } else {
                HStack {
                    Button("Run All Benchmarks") { store.runAllBenchmarks() }
                        .buttonStyle(.borderedProminent)
                        .disabled(store.isCollecting)
                    Text("About \(Int(store.benchmarkDurationSeconds) * BenchmarkKind.allCases.count) s in total")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }
        }
        .animation(.easeInOut(duration: 0.2), value: store.isBenchmarking)
    }
}

/// Thermal pressure, fan readings and CPU speed limit from the snapshot.
struct ThermalCard: View {
    @EnvironmentObject private var store: InspectionStore

    var body: some View {
        InspectorCard(title: "Thermal & Fans", systemImage: InspectionArea.thermal.systemImage, status: store.checks(in: [.thermal]).isEmpty ? nil : store.checks(in: [.thermal]).rolledUpStatus) {
            if let thermal = store.snapshot?.thermal {
                EvidenceRow(label: "Thermal state", value: thermal.thermalState.uiTitle)
                if let limit = thermal.cpuSpeedLimitPercent {
                    EvidenceRow(label: "CPU speed limit", value: "\(limit)%")
                }
                if !thermal.fanReadingSupported {
                    Text("Fan speeds could not be read on this Mac.")
                        .font(.callout)
                        .foregroundColor(.secondary)
                } else if thermal.fans.isEmpty {
                    Text("Fanless design — no fans to test.")
                        .font(.callout)
                        .foregroundColor(.secondary)
                } else {
                    ForEach(thermal.fans, id: \.index) { fan in
                        EvidenceRow(label: "Fan \(fan.index + 1)", value: fanDescription(fan))
                    }
                }
            } else {
                Text("Run automatic diagnostics to read thermal state and fan speeds.")
                    .font(.callout)
                    .foregroundColor(.secondary)
            }
        }
    }

    private func fanDescription(_ fan: FanReading) -> String {
        var text = "\(Self.rpm(fan.currentRPM)) rpm"
        if let min = fan.minRPM, let max = fan.maxRPM {
            text += " (range \(Self.rpm(min))–\(Self.rpm(max)))"
        }
        return text
    }

    private static func rpm(_ value: Double) -> Int {
        value.isFinite ? Int(min(max(value, 0), 20_000).rounded()) : 0
    }
}

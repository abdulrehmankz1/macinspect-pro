import SwiftUI
import MacInspectKit

struct SSDHealthView: View {
    @EnvironmentObject private var store: InspectionStore

    var body: some View {
        ScreenScaffold(title: "SSD Health", subtitle: "Capacity, SMART status and optional sequential read/write benchmarks.") {
            if let storage = store.snapshot?.storage {
                HStack(alignment: .top, spacing: Spacing.lg) {
                    deviceCard(storage)
                    volumeCard(storage)
                }
                smartCard(storage)
            }
            DiskBenchmarkCard()
            ResultListView(area: .storage)
        }
    }

    private func internalDevice(_ storage: StorageInfo) -> StorageDevice? {
        storage.devices.first { $0.isInternal == true } ?? storage.devices.first
    }

    private func deviceCard(_ storage: StorageInfo) -> some View {
        let device = internalDevice(storage)
        return InspectorCard(title: "Internal SSD", systemImage: "internaldrive") {
            if let device {
                EvidenceRow(label: "Device", value: device.model ?? device.name)
                EvidenceRow(label: "Capacity", value: Format.bytes(device.capacityBytes))
                EvidenceRow(label: "Interface", value: Format.text(device.protocolName))
                EvidenceRow(label: "SMART status", value: Format.text(device.smartStatus))
                EvidenceRow(label: "TRIM", value: Format.flag(device.trimSupported, yes: "Supported", no: "Not enabled"))
            } else {
                Text("No internal storage device was reported.")
                    .foregroundColor(.secondary)
            }
        }
    }

    private func volumeCard(_ storage: StorageInfo) -> some View {
        InspectorCard(title: "Startup Volume", systemImage: "externaldrive") {
            if let volume = storage.bootVolume, volume.totalBytes > 0 {
                let used = volume.totalBytes - min(volume.availableBytes, volume.totalBytes)
                let fraction = Double(used) / Double(volume.totalBytes)
                HStack(alignment: .firstTextBaseline) {
                    Text(Format.bytes(used))
                        .font(.system(size: 22, weight: .bold, design: .rounded))
                    Text("used of \(Format.bytes(volume.totalBytes))")
                        .foregroundColor(.secondary)
                }
                MeterBar(fraction: fraction, tint: fraction > 0.9 ? .orange : .accentColor, height: 10, accessibilityTitle: "Startup volume used")
                EvidenceRow(label: "Available", value: Format.bytes(volume.availableBytes))
                EvidenceRow(label: "File system", value: Format.text(volume.fileSystem))
            } else {
                Text("Volume capacity was not reported.")
                    .foregroundColor(.secondary)
            }
        }
    }

    @ViewBuilder
    private func smartCard(_ storage: StorageInfo) -> some View {
        let smart = internalDevice(storage)?.smart
        InspectorCard(title: "SMART / NVMe Health", systemImage: "heart.text.square") {
            if let smart {
                EvidenceRow(label: "Source", value: smart.source)
                EvidenceRow(label: "Overall assessment", value: Format.flag(smart.overallPassed, yes: "Passed", no: "Failed"))
                EvidenceRow(label: "Percentage used (wear)", value: Format.percent(smart.percentageUsed))
                EvidenceRow(label: "Available spare", value: Format.percent(smart.availableSparePercent))
                EvidenceRow(label: "Media errors", value: smart.mediaErrors.map { "\($0)" } ?? Format.unavailable)
                EvidenceRow(label: "Unsafe shutdowns", value: smart.unsafeShutdowns.map { "\($0)" } ?? Format.unavailable)
                EvidenceRow(label: "Power-on hours", value: smart.powerOnHours.map { "\($0) h" } ?? Format.unavailable)
                EvidenceRow(label: "Data written", value: Format.bytes(smart.dataWrittenBytes))
                EvidenceRow(label: "Data read", value: Format.bytes(smart.dataReadBytes))
                EvidenceRow(label: "Temperature", value: smart.temperatureCelsius.map { "\($0) °C" } ?? Format.unavailable)
            } else {
                Text("macOS only exposes a basic SMART verdict (Verified / Failing). Detailed NVMe wear data is not available without smartctl.")
                    .font(.callout)
                    .foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if !storage.smartctlAvailable {
                Label {
                    Text("Install smartmontools yourself (for example `brew install smartmontools`) to see NVMe wear, spare capacity and error logs. The app never installs software.")
                        .fixedSize(horizontal: false, vertical: true)
                } icon: {
                    Image(systemName: "terminal")
                }
                .font(.callout)
                .padding(Spacing.md)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.accentColor.opacity(0.08), in: RoundedRectangle(cornerRadius: Radius.control, style: .continuous))
            }
        }
    }
}

/// Run buttons and results for the two disk benchmarks.
struct DiskBenchmarkCard: View {
    @EnvironmentObject private var store: InspectionStore

    var body: some View {
        InspectorCard(title: "Disk Benchmarks", systemImage: "speedometer") {
            Text("Writes a temporary \(store.diskTestSizeMB) MB file, measures sequential throughput, then deletes it.")
                .font(.callout)
                .foregroundColor(.secondary)
            HStack(spacing: Spacing.md) {
                ForEach([BenchmarkKind.diskWrite, .diskRead]) { kind in
                    BenchmarkResultSummary(kind: kind)
                }
            }
            if store.isBenchmarking {
                BenchmarkActivityView()
            } else {
                HStack {
                    Button("Run Write Test") { store.runBenchmark(.diskWrite) }
                    Button("Run Read Test") { store.runBenchmark(.diskRead) }
                    Spacer()
                    Button("Benchmark settings") { store.selection = .performance }
                        .buttonStyle(.link)
                }
                .disabled(store.isCollecting)
            }
        }
    }
}

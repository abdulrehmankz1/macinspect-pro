import SwiftUI
import MacInspectKit

/// Side-by-side view of detected hardware and the catalog's valid configurations.
struct SpecComparisonCard: View {
    @EnvironmentObject private var store: InspectionStore
    let hardware: HardwareInfo
    let spec: MacModelSpec?

    var body: some View {
        InspectorCard(title: "Detected vs. Catalog", systemImage: "list.bullet.rectangle") {
            if spec == nil {
                Label("This model identifier is not in the built-in catalog (MacBook Air / Pro 2017–2023), so configurations cannot be cross-checked.", systemImage: "questionmark.circle")
                    .font(.callout)
                    .foregroundColor(.orange)
                    .fixedSize(horizontal: false, vertical: true)
            }
            VStack(spacing: Spacing.sm) {
                header
                Divider()
                ForEach(rows, id: \.label) { row in
                    comparisonRow(row)
                }
            }
            if let issues = spec?.knownIssues, !issues.isEmpty {
                Divider()
                SectionTitle(text: "Known issues for this model", systemImage: "exclamationmark.bubble")
                ForEach(issues, id: \.self) { issue in
                    Text("• \(issue)")
                        .font(.callout)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private struct Row {
        let label: String
        let detected: String
        let expected: String
    }

    private var rows: [Row] {
        let configs = spec?.coreConfigurations ?? []
        var rows: [Row] = []
        rows.append(Row(label: "Model", detected: Format.text(hardware.modelName), expected: spec.map { "\($0.marketingName) (\($0.year))" } ?? "—"))
        rows.append(Row(label: "Identifier", detected: Format.text(hardware.modelIdentifier), expected: spec?.modelIdentifiers.joined(separator: ", ") ?? "—"))
        rows.append(Row(label: "Chip", detected: Format.text(hardware.chipName ?? hardware.cpuBrand), expected: spec?.chipFamily ?? "—"))
        rows.append(Row(label: "CPU", detected: DeviceSummary.cpuDescription(hardware) ?? Format.unavailable, expected: Self.options(configs.map(\.cpuCores), unit: "cores")))
        rows.append(Row(label: "GPU", detected: hardware.gpuCoreCount.map { "\($0) cores" } ?? Format.text(hardware.gpuName), expected: Self.options(configs.compactMap(\.gpuCores), unit: "cores")))
        rows.append(Row(label: "Memory", detected: hardware.memoryBytes.map { "\($0 / 1_073_741_824) GB" } ?? Format.unavailable, expected: Self.options(spec?.memoryOptionsGB ?? [], unit: "GB")))
        rows.append(Row(label: "Storage", detected: Format.text(store.deviceSummary?.storage), expected: Self.options(spec?.storageOptionsGB ?? [], unit: "GB")))
        rows.append(Row(label: "Serial", detected: Redaction.apply(hardware.serialNumber, privacy: store.serialPrivacy), expected: "—"))
        rows.append(Row(label: "macOS", detected: Format.text(hardware.osVersion), expected: "—"))
        rows.append(Row(label: "Ports", detected: "Confirm physically", expected: spec.map { Self.ports($0.ports) } ?? "—"))
        rows.append(Row(label: "Features", detected: "—", expected: spec.map { Self.features($0) } ?? "—"))
        return rows
    }

    private var header: some View {
        HStack {
            Text("").frame(width: 110, alignment: .leading)
            Text("DETECTED").frame(maxWidth: .infinity, alignment: .leading)
            Text("CATALOG").frame(maxWidth: .infinity, alignment: .leading)
        }
        .font(.system(size: 10, weight: .semibold))
        .foregroundColor(.secondary)
    }

    private func comparisonRow(_ row: Row) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(row.label)
                .foregroundColor(.secondary)
                .frame(width: 110, alignment: .leading)
            Text(row.detected)
                .frame(maxWidth: .infinity, alignment: .leading)
                .textSelection(.enabled)
            Text(row.expected)
                .foregroundColor(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .font(.callout)
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .combine)
    }

    private static func options(_ values: [Int], unit: String) -> String {
        let unique = Array(Set(values)).sorted()
        guard !unique.isEmpty else { return "—" }
        return unique.map { String($0) }.joined(separator: " / ") + " \(unit)"
    }

    private static func ports(_ layout: MacModelSpec.PortLayout) -> String {
        var parts = ["\(layout.thunderboltOrUSBC)× Thunderbolt / USB-C"]
        if layout.usbA > 0 { parts.append("\(layout.usbA)× USB-A") }
        if layout.hdmi { parts.append("HDMI") }
        if layout.sdCardReader { parts.append("SD card") }
        if layout.magSafe { parts.append("MagSafe") }
        if layout.headphoneJack { parts.append("headphone jack") }
        return parts.joined(separator: ", ")
    }

    private static func features(_ spec: MacModelSpec) -> String {
        var parts: [String] = []
        if spec.hasTouchBar { parts.append("Touch Bar") }
        if spec.hasTouchID { parts.append("Touch ID") }
        parts.append(spec.hasFans ? "Fan-cooled" : "Fanless")
        if spec.hasForceTouchTrackpad { parts.append("Force Touch trackpad") }
        return parts.joined(separator: ", ")
    }
}

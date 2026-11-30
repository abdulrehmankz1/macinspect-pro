import SwiftUI
import MacInspectKit

struct PortsView: View {
    @EnvironmentObject private var store: InspectionStore
    @State private var pane: Pane = .overview

    enum Pane: String, CaseIterable, Identifiable, ScreenPane {
        case overview, tests
        var id: String { rawValue }
        var title: String { self == .overview ? "Overview" : "Interactive Tests" }
    }

    var body: some View {
        Group {
            switch pane {
            case .overview: overview
            case .tests: PortsTestsView()
            }
        }
        .animation(.easeInOut(duration: 0.2), value: pane)
        .panePicker($pane)
        .navigationTitle("Ports & Connectivity")
    }

    private var overview: some View {
        ScreenScaffold(title: "Ports & Connectivity", subtitle: "Buses and radios reported by macOS, then plug in a device for every port you care about.") {
            if let snapshot = store.snapshot {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 280), spacing: Spacing.lg, alignment: .top)], spacing: Spacing.lg) {
                    portsCard(snapshot.ports)
                    wifiCard(snapshot.wifi)
                    bluetoothCard(snapshot.bluetooth)
                }
            }
            ResultListView(area: .connectivity, sources: [.automatic], title: "Automatic Connectivity Checks")
            ManualTestStatusCard(areas: [.connectivity]) { pane = .tests }
        }
    }

    private func portsCard(_ ports: PortsInfo) -> some View {
        InspectorCard(title: "Ports", systemImage: "cable.connector") {
            EvidenceRow(label: "Thunderbolt buses", value: ports.thunderboltBusCount.map { "\($0)" } ?? Format.unavailable)
            EvidenceRow(label: "SD card reader", value: Format.flag(ports.sdCardReaderPresent, yes: "Present", no: "Not present"))
            EvidenceRow(label: "External displays", value: "\(ports.externalDisplayCount)")
            if ports.connectedDevices.isEmpty {
                Text("No devices connected").font(.callout).foregroundColor(.secondary)
            } else {
                SectionTitle(text: "Connected devices")
                ForEach(ports.connectedDevices.indices, id: \.self) { index in
                    let device = ports.connectedDevices[index]
                    EvidenceRow(label: device.name, value: Self.joined([device.bus, device.detail]))
                }
            }
        }
    }

    private func wifiCard(_ wifi: WiFiInfo) -> some View {
        InspectorCard(title: "Wi-Fi", systemImage: "wifi") {
            EvidenceRow(label: "Hardware", value: wifi.hardwarePresent ? (wifi.cardType ?? "Present") : "Not detected")
            EvidenceRow(label: "Powered on", value: Format.flag(wifi.isPoweredOn))
            EvidenceRow(label: "Connected", value: Format.flag(wifi.isAssociated))
            EvidenceRow(label: "Signal (RSSI)", value: wifi.rssi.map { "\($0) dBm" } ?? Format.unavailable)
            EvidenceRow(label: "Transmit rate", value: wifi.transmitRateMbps.map { "\(Format.number($0, fractionDigits: 0)) Mbps" } ?? Format.unavailable)
            EvidenceRow(label: "Mode", value: Self.joined([wifi.phyMode, wifi.band]))
        }
    }

    private static func joined(_ parts: [String?]) -> String {
        let text = parts.compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
        return text.isEmpty ? Format.unavailable : text
    }

    private func bluetoothCard(_ bluetooth: BluetoothInfo) -> some View {
        InspectorCard(title: "Bluetooth", systemImage: "dot.radiowaves.left.and.right") {
            EvidenceRow(label: "Hardware", value: bluetooth.hardwarePresent ? (bluetooth.chipset ?? "Present") : "Not detected")
            EvidenceRow(label: "Powered on", value: Format.flag(bluetooth.isPoweredOn))
            EvidenceRow(label: "Connected devices", value: bluetooth.connectedDeviceCount.map { "\($0)" } ?? Format.unavailable)
            EvidenceRow(label: "Paired devices", value: bluetooth.pairedDeviceCount.map { "\($0)" } ?? Format.unavailable)
            EvidenceRow(label: "Firmware", value: Format.text(bluetooth.firmwareVersion))
        }
    }
}

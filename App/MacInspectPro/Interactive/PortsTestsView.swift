import SwiftUI
import MacInspectKit

/// Guided port and connectivity checks; connection events captured while this screen is open become evidence.
struct PortsTestsView: View {
    @EnvironmentObject private var store: InspectionStore
    @StateObject private var monitor = PortActivityMonitor()
    @State private var sdCardConfirmed = false

    init() {}

    var body: some View {
        InteractiveTestPage(
            title: "Ports & Connectivity",
            systemImage: "cable.connector",
            subtitle: "Plug devices in while this screen is open. Attach and detach events are logged with timestamps and attached as evidence; you still decide each verdict."
        ) {
            statusCard
            usbCCard
            thunderboltCard
            hdmiCard
            sdCardCard
            magSafeCard
            externalDisplayCard
            wifiCard
            bluetoothCard
            eventLogCard
        }
        .onAppear {
            if let count = store.modelSpec?.ports.thunderboltOrUSBC { monitor.portCount = max(count, 1) }
            monitor.start()
        }
        .onDisappear { monitor.stop() }
    }

    // MARK: Derived evidence

    private func events(_ kind: PortEvent.Kind, connectOnly: Bool = true) -> [PortEvent] {
        monitor.events.filter { $0.kind == kind && (!connectOnly || $0.isConnect) }
    }

    private func evidence(for events: [PortEvent], label: String) -> [Evidence] {
        events.prefix(5).enumerated().map { index, event in
            Evidence(events.count > 1 ? "\(label) \(index + 1)" : label, [event.summary, event.detail].compactMap { $0 }.joined(separator: " · "))
        }
    }

    private var externalScreens: [PortActivityMonitor.ScreenSummary] { monitor.screens.filter { !$0.isBuiltIn } }

    private var displayEvidence: [Evidence] {
        var items = evidence(for: events(.display), label: "Display connected")
        if items.isEmpty, let screen = externalScreens.first {
            items.append(Evidence("External display present", "\(screen.name) (\(screen.resolution))"))
        }
        return items
    }

    private var fastLinkEvents: [PortEvent] {
        monitor.events.filter { $0.isConnect && ($0.kind == .thunderbolt || ($0.kind == .usb && ($0.usbSpeedCode ?? 0) >= 4)) }
    }

    // MARK: Cards

    private var statusCard: some View {
        InspectorCard(title: "Live Status", systemImage: "dot.radiowaves.left.and.right", status: nil) {
            InteractiveCheckRow(title: "Monitoring connections", isDetected: monitor.isMonitoring, detail: monitor.isMonitoring ? "Active while this screen is open" : nil)
            EvidenceRow(label: "Power", value: powerDescription)
            EvidenceRow(label: "Wi-Fi", value: wifiDescription)
            EvidenceRow(label: "Displays", value: monitor.screens.map { "\($0.name)\($0.isBuiltIn ? " (built-in)" : "")" }.joined(separator: ", "))
        }
    }

    private var usbCCard: some View {
        InspectorCard(title: ManualTestID.portUSBC.title, systemImage: "cable.connector", status: nil) {
            InteractiveStepList(steps: [
                "Click Arm next to a port, then plug a USB-C device, hub or the charger into that physical port.",
                "The attach event is captured for that port and the next port is armed automatically.",
                "Repeat on every port, counting from the left side rear to front, then the right side."
            ])
            if store.modelSpec == nil {
                Stepper("USB-C / Thunderbolt ports on this Mac: \(monitor.portCount)", value: $monitor.portCount, in: 1...4)
            }
            ForEach(1...max(monitor.portCount, 1), id: \.self) { port in
                portRow(port)
            }
            ManualVerdictBar(
                test: .portUSBC,
                evidence: usbCEvidence,
                passEnabled: capturedPortCount == monitor.portCount,
                passRequirement: "Pass unlocks after a connection is captured on every port (\(capturedPortCount)/\(monitor.portCount))."
            )
        }
    }

    private var capturedPortCount: Int { (1...max(monitor.portCount, 1)).filter { monitor.portCaptures[$0] != nil }.count }

    private var usbCEvidence: [Evidence] {
        (1...max(monitor.portCount, 1)).compactMap { port in
            monitor.portCaptures[port].map { Evidence("Port \(port)", [$0.summary, $0.detail].compactMap { $0 }.joined(separator: " · ")) }
        }
    }

    private func portRow(_ port: Int) -> some View {
        HStack(spacing: Spacing.sm) {
            Text("Port \(port)")
                .font(.callout.weight(.semibold))
                .frame(width: 56, alignment: .leading)
            if let event = monitor.portCaptures[port] {
                Image(systemName: "checkmark.circle.fill").foregroundColor(.green)
                VStack(alignment: .leading, spacing: 0) {
                    Text(event.summary).font(.callout)
                    if let detail = event.detail {
                        Text(detail).font(.caption).foregroundColor(.secondary)
                    }
                }
            } else if monitor.armedPort == port {
                ProgressView().controlSize(.small)
                Text("Waiting: plug a device or charger into this port…").font(.callout).foregroundColor(.accentColor)
            } else {
                Image(systemName: "circle").foregroundColor(.secondary)
                Text("Not captured yet").font(.callout).foregroundColor(.secondary)
            }
            Spacer()
            if monitor.portCaptures[port] != nil {
                Button("Clear") { monitor.clearCapture(port: port) }
            } else {
                Button(monitor.armedPort == port ? "Cancel" : "Arm") { monitor.arm(port: port) }
            }
        }
    }

    private var thunderboltCard: some View {
        InspectorCard(title: ManualTestID.portThunderbolt.title, systemImage: "bolt.horizontal", status: nil) {
            InteractiveStepList(steps: [
                "Connect a Thunderbolt device or a fast USB-C SSD (10 Gb/s or faster) to each port.",
                "A Thunderbolt connection or a SuperSpeed+ USB link is detected automatically.",
                "Optionally copy a large file to the SSD to confirm the transfer is stable."
            ])
            InteractiveCheckRow(title: "Thunderbolt or 10 Gb/s+ link detected", isDetected: !fastLinkEvents.isEmpty, detail: fastLinkEvents.first.map { InteractiveTime.clock($0.date) })
            if monitor.thunderboltSwitchesAtStart == 0 {
                Text("No Thunderbolt controller was reported to this app; rely on a fast USB-C SSD instead.")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
            ManualVerdictBar(
                test: .portThunderbolt,
                evidence: evidence(for: fastLinkEvents, label: "Fast link"),
                passEnabled: !fastLinkEvents.isEmpty,
                passRequirement: "Pass unlocks after a Thunderbolt device or a 10 Gb/s+ USB device is detected."
            )
        }
    }

    private var hdmiCard: some View {
        InspectorCard(title: ManualTestID.portHDMI.title, systemImage: "tv", status: nil) {
            if ManualTestID.portHDMI.applies(to: store.modelSpec) {
                InteractiveStepList(steps: [
                    "Connect an HDMI display or TV directly to the Mac's HDMI port.",
                    "The picture should appear within a few seconds, without flicker or dropouts.",
                    "If available, play audio and confirm it can be routed to the display."
                ])
                InteractiveCheckRow(title: "External display detected", isDetected: !displayEvidence.isEmpty)
            }
            ManualVerdictBar(
                test: .portHDMI,
                evidence: displayEvidence,
                passEnabled: !displayEvidence.isEmpty,
                passRequirement: "Pass unlocks once an external display is detected."
            )
        }
    }

    private var sdCardCard: some View {
        InspectorCard(title: ManualTestID.portSDCard.title, systemImage: "sdcard", status: nil) {
            let mounts = events(.volume)
            let detected = mounts.contains { $0.isBuiltInSDReader == true }
            if ManualTestID.portSDCard.applies(to: store.modelSpec) {
                InteractiveStepList(steps: [
                    "Insert an SD card into the SD slot; it should mount in Finder within a few seconds.",
                    "Open a file from the card, then eject it before removing."
                ])
                InteractiveCheckRow(
                    title: detected ? "Card mounted from the built-in SD reader" : "Volume mounted",
                    isDetected: detected || !mounts.isEmpty,
                    detail: mounts.first.map { InteractiveTime.clock($0.date) }
                )
                if !mounts.isEmpty, !detected {
                    Toggle("The mounted volume is the card in the SD slot", isOn: $sdCardConfirmed)
                        .toggleStyle(.checkbox)
                        .font(.callout)
                }
            }
            ManualVerdictBar(
                test: .portSDCard,
                evidence: sdCardEvidence(mounts: mounts, detected: detected),
                passEnabled: detected || (sdCardConfirmed && !mounts.isEmpty),
                passRequirement: "Pass unlocks once a card mounts from the SD slot."
            )
        }
    }

    private func sdCardEvidence(mounts: [PortEvent], detected: Bool) -> [Evidence] {
        var items = evidence(for: mounts, label: "Volume")
        if detected {
            items.append(Evidence("Device", "Built-in SD reader (detected)"))
        } else if sdCardConfirmed {
            items.append(Evidence("Device", "SD slot (confirmed by inspector)"))
        }
        return items
    }

    private var magSafeCard: some View {
        InspectorCard(title: ManualTestID.portMagSafe.title, systemImage: "powerplug", status: nil) {
            let connections = events(.power)
            if ManualTestID.portMagSafe.applies(to: store.modelSpec) {
                InteractiveStepList(steps: [
                    "Unplug the charger, then attach the MagSafe connector; it should snap in firmly.",
                    "The connector LED should light (amber while charging, green when full).",
                    "The connection is detected automatically; wiggle the cable gently to check it does not drop out."
                ])
                InteractiveCheckRow(title: "Charger connection detected", isDetected: !connections.isEmpty, detail: connections.first.map { InteractiveTime.clock($0.date) })
            }
            ManualVerdictBar(
                test: .portMagSafe,
                evidence: evidence(for: connections, label: "Charger connected") + chargingEvidence,
                passEnabled: !connections.isEmpty,
                passRequirement: "Pass unlocks after a charger connection is detected while this screen is open."
            )
        }
    }

    private var chargingEvidence: [Evidence] {
        guard let power = monitor.power, power.externalConnected else { return [] }
        return [Evidence("Charging", power.isCharging == true ? "Yes" : (power.isCharging == false ? "No (on AC power)" : "Unknown"))]
    }

    private var externalDisplayCard: some View {
        InspectorCard(title: ManualTestID.externalDisplay.title, systemImage: "display.2", status: nil) {
            InteractiveStepList(steps: [
                "Connect an external monitor (USB-C, Thunderbolt or HDMI).",
                "Check the picture at its native resolution and drag a window between both screens."
            ])
            InteractiveCheckRow(title: "External display detected", isDetected: !displayEvidence.isEmpty, detail: externalScreens.first?.name)
            ManualVerdictBar(
                test: .externalDisplay,
                evidence: displayEvidence,
                passEnabled: !displayEvidence.isEmpty,
                passRequirement: "Pass unlocks once an external display is detected."
            )
        }
    }

    private var wifiCard: some View {
        InspectorCard(title: ManualTestID.wifiConnection.title, systemImage: "wifi", status: nil) {
            InteractiveStepList(steps: [
                "Join a Wi-Fi network and load a web page or run a speed test.",
                "Stay a few meters from the router; the signal should be stable. The network name is never read."
            ])
            InteractiveCheckRow(title: "Wi-Fi on and connected", isDetected: wifiConnected, detail: wifiDescription)
            ManualVerdictBar(
                test: .wifiConnection,
                evidence: wifiEvidence,
                passEnabled: wifiConnected,
                passRequirement: "Pass unlocks while Wi-Fi is on and connected to a network."
            )
        }
    }

    private var wifiConnected: Bool { monitor.wifi?.poweredOn == true && monitor.wifi?.rssi != nil }

    private var wifiEvidence: [Evidence] {
        guard let wifi = monitor.wifi, let rssi = wifi.rssi else { return [] }
        let rounded = Int((Double(rssi) / 5).rounded()) * 5
        return [
            Evidence("Interface", wifi.interfaceName ?? "Wi-Fi"),
            Evidence("Signal", "about \(rounded) dBm (\(Self.signalQuality(rssi)))")
        ]
    }

    private static func signalQuality(_ rssi: Int) -> String {
        switch rssi {
        case (-60)...: "excellent"
        case (-70)..<(-60): "good"
        case (-80)..<(-70): "fair"
        default: "weak"
        }
    }

    private var bluetoothCard: some View {
        InspectorCard(title: ManualTestID.bluetoothDevice.title, systemImage: "wave.3.right", status: nil) {
            InteractiveStepList(steps: [
                "Open System Settings › Bluetooth and make sure Bluetooth is on.",
                "Pair a mouse, keyboard or headphones and use it for a minute.",
                "Audio should not stutter and input should not lag. This app does not access Bluetooth itself."
            ])
            ManualVerdictBar(test: .bluetoothDevice)
        }
    }

    private var eventLogCard: some View {
        InspectorCard(title: "Event Log", systemImage: "list.bullet.rectangle", status: nil) {
            if monitor.events.isEmpty {
                Text("No events yet. Plug in a device, charger, card or display.")
                    .font(.callout)
                    .foregroundColor(.secondary)
            } else {
                ForEach(monitor.events.prefix(50)) { event in
                    HStack(alignment: .firstTextBaseline, spacing: Spacing.sm) {
                        Text(InteractiveTime.clock(event.date))
                            .font(.caption.monospacedDigit())
                            .foregroundColor(.secondary)
                            .frame(width: 72, alignment: .leading)
                        Image(systemName: event.kind.systemImage)
                            .foregroundColor(event.isConnect ? .green : .secondary)
                            .frame(width: 18)
                        VStack(alignment: .leading, spacing: 0) {
                            Text(event.title).font(.callout)
                            if let detail = event.detail {
                                Text(detail).font(.caption).foregroundColor(.secondary)
                            }
                        }
                        Spacer()
                    }
                }
                HStack {
                    Spacer()
                    Button("Clear Log") { monitor.clearLog() }
                }
            }
        }
    }

    // MARK: Descriptions

    private var powerDescription: String {
        guard let power = monitor.power else { return "Unknown" }
        guard power.externalConnected else { return "On battery\(power.batteryPercent.map { " (\($0)%)" } ?? "")" }
        var parts = ["Charger connected"]
        if let watts = power.watts { parts.append("\(watts) W") }
        if let name = power.adapterName { parts.append(name) }
        if let charging = power.isCharging { parts.append(charging ? "charging" : "not charging") }
        return parts.joined(separator: " · ")
    }

    private var wifiDescription: String {
        guard let wifi = monitor.wifi else { return "Unknown" }
        guard wifi.poweredOn else { return wifi.interfaceName == nil ? "No Wi-Fi interface" : "Off" }
        guard let rssi = wifi.rssi else { return "On, not connected" }
        let rate = wifi.transmitRateMbps.map { String(format: " · %.0f Mb/s", $0) } ?? ""
        return "\(rssi) dBm\(rate)"
    }
}

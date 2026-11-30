import Foundation

extension DiagnosticEvaluator {
    static let weakSignalRSSI = -75

    /// True when the probe itself reported an error for this subsystem, so missing data is not a hardware verdict.
    static func probeFailed(_ snapshot: SystemSnapshot, keywords: [String]) -> Bool {
        snapshot.collectionErrors.contains { error in
            let lower = error.lowercased()
            return keywords.contains { lower.contains($0) }
        }
    }

    // MARK: Display

    static func displayCheck(_ displays: [DisplayInfo], factory: EvalResultFactory) -> CheckResult {
        let title = "Built-in Display"
        let limitations = ["Detects the panel only; dead pixels, backlight bleed and colour issues need the manual display tests."]
        guard !displays.isEmpty else {
            return factory.make("display.builtIn", .display, title, .unknown, "Display information could not be read.",
                                limitations: limitations)
        }
        let external = displays.filter { !$0.isBuiltIn }
        guard let panel = displays.first(where: { $0.isBuiltIn }) else {
            return factory.make("display.builtIn", .display, title, .warning,
                                "Built-in display not detected — the lid may be closed or the panel disconnected.",
                                evidence: external.map { Evidence("External display", $0.name) }, limitations: limitations,
                                recommendation: "Open the lid and re-run the scan.")
        }
        var evidence = [Evidence("Panel", panel.name)]
        if let width = panel.pixelWidth, let height = panel.pixelHeight { evidence.append(Evidence("Resolution", "\(width) × \(height)")) }
        if let refresh = panel.refreshRateHz { evidence.append(Evidence("Refresh rate", "\(EvalFormat.number(refresh, decimals: 0)) Hz")) }
        if let edr = panel.supportsEDR { evidence.append(Evidence("EDR / XDR", edr ? "Supported" : "Not supported")) }
        if let type = panel.displayType { evidence.append(Evidence("Type", type)) }
        evidence += external.map { Evidence("External display", $0.name) }
        return factory.make("display.builtIn", .display, title, .pass, "Built-in display detected by macOS.",
                            evidence: evidence, limitations: limitations)
    }

    // MARK: Connectivity

    static func connectivityChecks(_ snapshot: SystemSnapshot, spec: MacModelSpec?, factory: EvalResultFactory) -> [CheckResult] {
        var results = [wifiCheck(snapshot, factory: factory), bluetoothCheck(snapshot, factory: factory),
                       thunderboltCheck(snapshot.ports, spec: spec, factory: factory)]
        if let spec, spec.ports.sdCardReader {
            results.append(sdReaderCheck(snapshot.ports, factory: factory))
        }
        return results
    }

    static func wifiCheck(_ snapshot: SystemSnapshot, factory: EvalResultFactory) -> CheckResult {
        let wifi = snapshot.wifi
        let title = "Wi-Fi"
        guard wifi.hardwarePresent else {
            if probeFailed(snapshot, keywords: ["wi-fi", "wifi", "wlan", "airport", "corewlan"]) {
                return factory.make("connectivity.wifi", .connectivity, title, .unknown, "The Wi-Fi probe failed, so the Wi-Fi hardware could not be read.")
            }
            return factory.make("connectivity.wifi", .connectivity, title, .fail, "No Wi-Fi hardware detected.",
                                limitations: ["A disabled or failed Wi-Fi module can look identical to a missing one."],
                                recommendation: "Wi-Fi is built into every MacBook; this indicates a hardware fault.")
        }
        var evidence = [Evidence("Interface", wifi.interfaceName ?? "Not available"), Evidence("Powered", EvalFormat.onOff(wifi.isPoweredOn)),
                        Evidence("Connected to a network", EvalFormat.yesNo(wifi.isAssociated))]
        if let rssi = wifi.rssi { evidence.append(Evidence("Signal (RSSI)", "\(rssi) dBm")) }
        if let noise = wifi.noise { evidence.append(Evidence("Noise", "\(noise) dBm")) }
        if let rate = wifi.transmitRateMbps { evidence.append(Evidence("Transmit rate", "\(EvalFormat.number(rate, decimals: 0)) Mbps")) }
        if let phy = wifi.phyMode { evidence.append(Evidence("PHY mode", phy)) }
        if let band = wifi.band { evidence.append(Evidence("Band", band)) }
        if let card = wifi.cardType { evidence.append(Evidence("Card", card)) }
        switch wifi.isPoweredOn {
        case .some(false):
            return factory.make("connectivity.wifi", .connectivity, title, .warning, "Wi-Fi hardware present but turned off.",
                                evidence: evidence, recommendation: "Turn Wi-Fi on and join a network to verify it.")
        case .none:
            return factory.make("connectivity.wifi", .connectivity, title, .unknown,
                                "Wi-Fi hardware present; power state could not be read.", evidence: evidence)
        case .some(true):
            if wifi.isAssociated == true, let rssi = wifi.rssi, rssi < weakSignalRSSI {
                return factory.make("connectivity.wifi", .connectivity, title, .warning,
                                    "Connected with a weak signal (\(rssi) dBm).", evidence: evidence,
                                    limitations: ["Signal depends on distance to the router; a weak reading near the router can indicate antenna damage."],
                                    recommendation: "Move closer to the router and re-check.")
            }
            let summary = wifi.isAssociated == true ? "Wi-Fi hardware working and connected." : "Wi-Fi hardware present and powered (not connected)."
            return factory.make("connectivity.wifi", .connectivity, title, .pass, summary, evidence: evidence,
                                limitations: ["Throughput and range need the manual Wi-Fi connection test."])
        }
    }

    static func bluetoothCheck(_ snapshot: SystemSnapshot, factory: EvalResultFactory) -> CheckResult {
        let bluetooth = snapshot.bluetooth
        let title = "Bluetooth"
        guard bluetooth.hardwarePresent else {
            if probeFailed(snapshot, keywords: ["bluetooth"]) {
                return factory.make("connectivity.bluetooth", .connectivity, title, .unknown, "The Bluetooth probe failed, so the controller could not be read.")
            }
            return factory.make("connectivity.bluetooth", .connectivity, title, .fail, "No Bluetooth controller detected.",
                                recommendation: "Bluetooth is built into every MacBook; this indicates a hardware fault.")
        }
        var evidence = [Evidence("Powered", EvalFormat.onOff(bluetooth.isPoweredOn))]
        if let chipset = bluetooth.chipset { evidence.append(Evidence("Chipset", chipset)) }
        if let firmware = bluetooth.firmwareVersion { evidence.append(Evidence("Firmware", firmware)) }
        if let connected = bluetooth.connectedDeviceCount { evidence.append(Evidence("Connected devices", "\(connected)")) }
        switch bluetooth.isPoweredOn {
        case .some(true):
            return factory.make("connectivity.bluetooth", .connectivity, title, .pass, "Bluetooth controller present and powered.",
                                evidence: evidence, limitations: ["Pairing a device is confirmed in the manual Bluetooth test."])
        case .some(false):
            return factory.make("connectivity.bluetooth", .connectivity, title, .warning, "Bluetooth present but turned off.",
                                evidence: evidence, recommendation: "Turn Bluetooth on and pair a device to verify it.")
        case .none:
            return factory.make("connectivity.bluetooth", .connectivity, title, .unknown,
                                "Bluetooth present; power state could not be read.", evidence: evidence)
        }
    }

    static func thunderboltCheck(_ ports: PortsInfo, spec: MacModelSpec?, factory: EvalResultFactory) -> CheckResult {
        let title = "Thunderbolt / USB-C Controllers"
        let limitations = ["Controllers being present does not prove each physical port works; test every port manually."]
        guard let buses = ports.thunderboltBusCount else {
            return factory.make("connectivity.thunderbolt", .connectivity, title, .unknown,
                                "Thunderbolt controller information could not be read.", limitations: limitations)
        }
        var evidence = [Evidence("Thunderbolt buses", "\(buses)")]
        if let spec { evidence.append(Evidence("Expected Thunderbolt/USB-C ports", "\(spec.ports.thunderboltOrUSBC)")) }
        if ports.externalDisplayCount > 0 { evidence.append(Evidence("External displays", "\(ports.externalDisplayCount)")) }
        evidence += ports.connectedDevices.map { Evidence("Connected (\($0.bus))", $0.name + ($0.detail.map { " — \($0)" } ?? "")) }
        if buses == 0 {
            return factory.make("connectivity.thunderbolt", .connectivity, title, .warning,
                                "No Thunderbolt controller reported.", evidence: evidence, limitations: limitations,
                                recommendation: "Test each USB-C port with a device and a charger.")
        }
        return factory.make("connectivity.thunderbolt", .connectivity, title, .pass,
                            "\(buses) Thunderbolt bus(es) detected.", evidence: evidence, limitations: limitations)
    }

    static func sdReaderCheck(_ ports: PortsInfo, factory: EvalResultFactory) -> CheckResult {
        let title = "SD Card Reader"
        switch ports.sdCardReaderPresent {
        case .some(true):
            return factory.make("connectivity.sdCardReader", .connectivity, title, .pass, "SD card reader detected.",
                                evidence: [Evidence("SD reader", "Present")],
                                limitations: ["Reading a card is confirmed in the manual SD card test."])
        case .some(false):
            return factory.make("connectivity.sdCardReader", .connectivity, title, .warning,
                                "This model has an SD card reader, but none was detected.", evidence: [Evidence("SD reader", "Not detected")],
                                recommendation: "Insert a card and run the manual SD card test.")
        case .none:
            return factory.make("connectivity.sdCardReader", .connectivity, title, .unknown, "This model has an SD card reader, but its status could not be read.")
        }
    }

    // MARK: Thermal

    static func thermalChecks(_ thermal: ThermalInfo, hardware: HardwareInfo, spec: MacModelSpec?, factory: EvalResultFactory) -> [CheckResult] {
        var results = [thermalStateCheck(thermal, factory: factory), fanCheck(thermal, hardware: hardware, spec: spec, factory: factory)]
        if let limit = thermal.cpuSpeedLimitPercent {
            let evidence = [Evidence("CPU speed limit", "\(limit)%")]
            results.append(limit < 100
                ? factory.make("thermal.cpuSpeedLimit", .thermal, "CPU Speed Limit", .warning,
                               "macOS is limiting CPU speed to \(limit)%.", evidence: evidence,
                               limitations: ["Can be temporary after heavy load or while charging in a hot room."],
                               recommendation: "Let the Mac cool and re-check; a persistent limit points to cooling or sensor faults.")
                : factory.make("thermal.cpuSpeedLimit", .thermal, "CPU Speed Limit", .pass, "No CPU speed limit in effect.", evidence: evidence))
        }
        return results
    }

    static func thermalStateCheck(_ thermal: ThermalInfo, factory: EvalResultFactory) -> CheckResult {
        let title = "Thermal State"
        let evidence = [Evidence("macOS thermal state", thermal.thermalState.rawValue.capitalized)]
        switch thermal.thermalState {
        case .nominal, .fair:
            return factory.make("thermal.state", .thermal, title, .pass, "Thermal pressure is \(thermal.thermalState.rawValue).",
                                evidence: evidence)
        case .serious:
            return factory.make("thermal.state", .thermal, title, .warning, "Thermal pressure is serious — the Mac is throttling.",
                                evidence: evidence, recommendation: "Let it idle and re-check; persistent heat suggests dust or cooling faults.")
        case .critical:
            return factory.make("thermal.state", .thermal, title, .fail, "Thermal pressure is critical.", evidence: evidence,
                                recommendation: "Have the cooling system inspected before buying.")
        case .unknown:
            return factory.make("thermal.state", .thermal, title, .unknown, "Thermal state could not be read.", evidence: evidence)
        }
    }

    static func fanCheck(_ thermal: ThermalInfo, hardware: HardwareInfo, spec: MacModelSpec?, factory: EvalResultFactory) -> CheckResult {
        let title = "Fans"
        guard thermal.fanReadingSupported else {
            if spec?.hasFans == false {
                return factory.make("thermal.fans", .thermal, title, .notSupported, "Fanless design — this model has no fans to test.")
            }
            return factory.make("thermal.fans", .thermal, title, .unknown, "Fan speeds could not be read from the SMC.",
                                recommendation: "Run a benchmark and listen for the fans spinning up.")
        }
        let fans = thermal.fans
        guard !fans.isEmpty else {
            switch spec?.hasFans {
            case .some(false):
                return factory.make("thermal.fans", .thermal, title, .notSupported, "Fanless design — there are no fans to test.")
            case .some(true):
                return factory.make("thermal.fans", .thermal, title, .fail,
                                    "No fans reported, but this model has fans — a fan may be missing or disconnected.",
                                    recommendation: "Have the cooling system inspected.")
            case .none:
                return factory.make("thermal.fans", .thermal, title, .notSupported,
                                    "The SMC reports no fans (a fanless design); the model is not in the catalog, so this cannot be confirmed.",
                                    limitations: [noCatalogLimitation])
            }
        }
        let evidence = fans.map { fan -> Evidence in
            var text = "\(EvalFormat.number(fan.currentRPM, decimals: 0)) rpm"
            if let low = fan.minRPM, let high = fan.maxRPM {
                text += " (range \(EvalFormat.number(low, decimals: 0))–\(EvalFormat.number(high, decimals: 0)))"
            }
            return Evidence("Fan \(fan.index + 1)", text)
        }
        let spinning = fans.filter { $0.currentRPM > 0 }
        let hot = thermal.thermalState == .serious || thermal.thermalState == .critical
        if !spinning.isEmpty && spinning.count < fans.count {
            return factory.make("thermal.fans", .thermal, title, .warning,
                                "\(fans.count - spinning.count) fan(s) report 0 rpm while another spins.", evidence: evidence,
                                recommendation: "Run a benchmark and listen; a stopped fan needs repair.")
        }
        if spinning.isEmpty {
            if hot {
                return factory.make("thermal.fans", .thermal, title, .warning,
                                    "Fans report 0 rpm under serious thermal pressure.", evidence: evidence,
                                    recommendation: "A fan should be spinning; have the cooling system inspected.")
            }
            let appleSilicon = spec?.isAppleSilicon ?? hardware.isAppleSilicon
            let summary = appleSilicon
                ? "Fans idle at 0 rpm (normal at light load on Apple silicon); re-check after a benchmark."
                : "All fans report 0 rpm at idle; re-check after a benchmark."
            return factory.make("thermal.fans", .thermal, title, .warning, summary, evidence: evidence,
                                limitations: ["A stopped fan at idle cannot be distinguished from a dead fan until load is applied."])
        }
        let outOfRange = fans.filter { fan in
            guard let low = fan.minRPM, let high = fan.maxRPM, high > 0 else { return false }
            return fan.currentRPM < low * 0.9 || fan.currentRPM > high * 1.1
        }
        if !outOfRange.isEmpty {
            return factory.make("thermal.fans", .thermal, title, .warning, "A fan is running outside its rated range.",
                                evidence: evidence, recommendation: "Re-check after the Mac settles; faulty fans or sensors cause this.")
        }
        let limitations = fans.contains { $0.minRPM == nil || $0.maxRPM == nil } ? ["Rated fan range unavailable for at least one fan."] : []
        return factory.make("thermal.fans", .thermal, title, .pass, "All \(fans.count) fan(s) spinning normally.",
                            evidence: evidence, limitations: limitations + ["Fan noise (grinding, rattling) must be judged by ear."])
    }

    // MARK: Audio & camera

    static func audioVideoChecks(_ av: AudioVideoInfo, factory: EvalResultFactory) -> [CheckResult] {
        [audioCheck(av, factory: factory), cameraCheck(av, factory: factory)]
    }

    static func audioCheck(_ av: AudioVideoInfo, factory: EvalResultFactory) -> CheckResult {
        let title = "Audio Devices"
        var evidence = [Evidence("Built-in speakers", EvalFormat.yesNo(av.builtInSpeakersPresent)),
                        Evidence("Built-in microphone", EvalFormat.yesNo(av.builtInMicrophonePresent))]
        evidence += av.outputDevices.map { Evidence("Output", $0) }
        evidence += av.inputDevices.map { Evidence("Input", $0) }
        let limitations = ["Device presence only; sound quality, crackling and left/right balance need the manual audio tests."]
        var missing: [String] = []
        if av.builtInSpeakersPresent == false { missing.append("built-in speakers") }
        if av.builtInMicrophonePresent == false { missing.append("built-in microphone") }
        if !missing.isEmpty {
            return factory.make("audio.devices", .audio, title, .warning,
                                "Not detected: " + missing.joined(separator: ", ") + ".", evidence: evidence,
                                limitations: limitations + ["On some Intel models connected headphones hide the internal speakers."],
                                recommendation: "Unplug headphones/adapters and re-scan; then run the speaker and microphone tests.")
        }
        if av.builtInSpeakersPresent == true && av.builtInMicrophonePresent == true {
            return factory.make("audio.devices", .audio, title, .pass, "Built-in speakers and microphone detected.",
                                evidence: evidence, limitations: limitations)
        }
        return factory.make("audio.devices", .audio, title, .unknown, "Built-in audio devices could not be identified.",
                            evidence: evidence, limitations: limitations)
    }

    static func cameraCheck(_ av: AudioVideoInfo, factory: EvalResultFactory) -> CheckResult {
        let title = "Camera Devices"
        let limitations = ["Device presence only; image quality is confirmed in the manual camera test."]
        guard !av.cameras.isEmpty else {
            return factory.make("camera.devices", .camera, title, .warning, "No camera detected.",
                                limitations: limitations + ["Another app holding the camera does not hide it, so absence suggests a disconnected or failed camera."],
                                recommendation: "Run the manual camera test.")
        }
        return factory.make("camera.devices", .camera, title, .pass, "Camera detected: " + av.cameras.joined(separator: ", ") + ".",
                            evidence: av.cameras.map { Evidence("Camera", $0) }, limitations: limitations)
    }
}

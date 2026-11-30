import Foundation

/// Collects a real snapshot from this Mac using read-only, root-free probes.
public struct LiveSnapshotProvider: SnapshotProvider {
    /// smartctl is third-party and user-writable, so it only runs when the user explicitly opts in.
    public let allowThirdPartySmartctl: Bool

    public init(allowThirdPartySmartctl: Bool = false) {
        self.allowThirdPartySmartctl = allowThirdPartySmartctl
    }

    public var isSimulated: Bool { false }

    public func collect(progress: @escaping @Sendable (String) -> Void) async -> SystemSnapshot {
        progress("Starting system profile…")
        // Slow command-line probes run in the background while fast in-process probes run below.
        async let profilerBatches = SystemProfilerProbe.run()
        async let securityProbe = SecurityProbe.collect()

        var errors: [String] = []

        progress("Reading processor and memory…")
        let sysctl = SysctlProbe.read()
        let isAppleSilicon = sysctl.isAppleSiliconHardware

        progress("Reading battery…")
        let registryBattery = BatteryProbe.read(errors: &errors, isAppleSilicon: isAppleSilicon)

        progress("Reading GPU…")
        let appleGPUCores = isAppleSilicon ? GPUProbe.appleGPUCoreCount() : nil

        progress("Reading fans and thermal state…")
        let fanResult = SMCFanProbe.read()
        if let fanError = fanResult.error { errors.append(fanError) }
        let thermalLevel = ThermalProbe.currentLevel()
        var cpuSpeedLimit: Int?
        if !isAppleSilicon {
            cpuSpeedLimit = await ThermalProbe.cpuSpeedLimitPercent(errors: &errors)
        }

        progress("Reading Wi-Fi…")
        let liveWiFi = WiFiProbe.read()

        progress("Reading audio devices and cameras…")
        let audioDevices = AudioDeviceProbe.devices()
        if audioDevices == nil { errors.append("Audio: CoreAudio device list unavailable.") }
        let cameras = CameraProbe.cameraNames()

        progress("Reading displays…")
        let screens = await MainActor.run { DisplayProbe.screens() }

        progress("Reading startup volume…")
        let bootVolume = VolumeProbe.bootVolume()
        if bootVolume == nil { errors.append("Storage: startup volume capacity unavailable.") }

        progress("Reading system profile…")
        let batches = await profilerBatches
        let document = SystemProfilerProbe.document(from: batches, errors: &errors)
        let profileHardware = SPHardwareParser.parse(document)
        if profileHardware == nil { errors.append("Hardware: system_profiler hardware overview unavailable.") }
        let power = SPPowerParser.parse(document)
        let displaysSummary = SPDisplaysParser.parse(document)
        if displaysSummary == nil { errors.append("Displays: system_profiler display data unavailable.") }

        let hardware = SnapshotAssembler.hardware(
            sysctl: sysctl,
            profile: profileHardware,
            memoryType: SPMemoryParser.parse(document),
            gpus: displaysSummary?.gpus ?? [],
            appleGPUCores: appleGPUCores
        )

        let battery = SnapshotAssembler.battery(registry: registryBattery, power: power)
        if registryBattery == nil && power == nil {
            errors.append("Battery: no battery data could be read.")
        }

        progress("Reading SSD health…")
        let drives = SPStorageParser.parse(document)
        if drives.isEmpty { errors.append("Storage: no internal drives reported by system_profiler.") }
        let smartctlDisk = drives.first { $0.isInternal != false && $0.bsdName != nil }?.bsdName ?? "disk0"
        var smartctlDetails: SMARTDetails?
        let smartctlInstalled = SmartctlProbe.isInstalled
        if smartctlInstalled && allowThirdPartySmartctl {
            smartctlDetails = await SmartctlProbe.read(bsdName: smartctlDisk, errors: &errors)
        }
        let storage = SnapshotAssembler.storage(
            devices: drives,
            bootVolume: bootVolume,
            smartctlAvailable: smartctlInstalled,
            smartctl: smartctlDetails,
            smartctlDisk: smartctlDisk
        )

        let displays = DisplayMerger.merge(profiler: displaysSummary?.displays ?? [], screens: screens)
        let ports = SPPortsParser.parse(document)

        var bluetooth = BluetoothInfo()
        if let parsedBluetooth = SPBluetoothParser.parse(document) {
            bluetooth = parsedBluetooth
        } else {
            errors.append("Bluetooth: controller information unavailable.")
        }

        progress("Checking security settings…")
        let securityResult = await securityProbe
        errors.append(contentsOf: securityResult.errors)
        let security = mergeSecurity(
            securityResult.info, document: document, hardware: profileHardware, isAppleSilicon: hardware.isAppleSilicon, errors: &errors
        )

        progress("Finishing…")
        return SystemSnapshot(
            hardware: hardware,
            battery: battery,
            storage: storage,
            displays: displays,
            wifi: SnapshotAssembler.wifi(live: liveWiFi, profile: SPAirPortParser.parse(document)),
            bluetooth: bluetooth,
            ports: PortsInfo(
                thunderboltBusCount: ports.thunderboltBusCount,
                connectedDevices: ports.devices,
                sdCardReaderPresent: SPCardReaderParser.parse(document),
                externalDisplayCount: displays.filter { !$0.isBuiltIn }.count
            ),
            thermal: ThermalInfo(
                thermalState: thermalLevel,
                fanReadingSupported: fanResult.supported,
                fans: fanResult.fans,
                cpuSpeedLimitPercent: cpuSpeedLimit
            ),
            security: security,
            audioVideo: SnapshotAssembler.audioVideo(devices: audioDevices, cameras: cameras),
            collectedAt: Date(),
            isSimulated: false,
            collectionErrors: errors
        )
    }

    /// Adds Activation Lock, configuration profiles and Secure Boot facts that only system_profiler exposes.
    private func mergeSecurity(
        _ base: SecurityInfo, document: SystemProfilerDocument, hardware: SPHardwareSummary?, isAppleSilicon: Bool, errors: inout [String]
    ) -> SecurityInfo {
        var info = base
        info.activationLockRaw = hardware?.activationLockRaw
        info.activationLockEnabled = hardware?.activationLockEnabled
        if info.activationLockRaw == nil {
            errors.append("Activation Lock: status not reported by system_profiler.")
        }

        if let profiles = SPConfigurationProfileParser.parse(document) {
            info.configurationProfileCount = profiles.count
            info.profileNames = profiles.names
        } else {
            errors.append("Profiles: configuration profile list unavailable.")
        }

        let bridge = SPiBridgeParser.parse(document)
        info.secureBootPolicy = bridge?.secureBootPolicy
        if isAppleSilicon {
            info.hasSecureEnclaveChip = true
        } else if bridge?.hasT1OrT2 == true {
            info.hasSecureEnclaveChip = true
        } else if document.contains(.iBridge) {
            info.hasSecureEnclaveChip = false
        }
        if info.secureBootPolicy == nil {
            if isAppleSilicon {
                errors.append("Secure Boot: the Apple Silicon startup security policy can only be read from Recovery or with root; not available.")
            } else if bridge?.hasT1OrT2 == true {
                errors.append("Secure Boot: the T2 policy was not reported by system_profiler.")
            }
        }
        return info
    }
}

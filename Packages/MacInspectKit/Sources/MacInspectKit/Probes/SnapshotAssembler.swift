import Foundation

/// Merges live probe facts with system_profiler facts into the shared snapshot structs. Live readings win.
enum SnapshotAssembler {
    static func hardware(
        sysctl: SysctlFacts, profile: SPHardwareSummary?, memoryType: String?, gpus: [SPGPUSummary], appleGPUCores: Int?
    ) -> HardwareInfo {
        let isAppleSilicon = sysctl.isAppleSiliconHardware || profile?.chipType != nil
        // Under Rosetta, machdep.cpu.brand_string reports a virtual CPU, so prefer the profiler chip name.
        let liveBrand = sysctl.isTranslated == true ? nil : sysctl.cpuBrand
        let cpuBrand = liveBrand ?? profile?.chipType ?? profile?.cpuType
        let gpu = isAppleSilicon ? gpus.first : (gpus.first { $0.isIntegrated == false } ?? gpus.first)

        return HardwareInfo(
            modelIdentifier: sysctl.modelIdentifier ?? profile?.modelIdentifier,
            modelName: profile?.modelName,
            modelNumber: profile?.modelNumber,
            chipName: profile?.chipType ?? cpuBrand,
            isAppleSilicon: isAppleSilicon,
            cpuBrand: cpuBrand,
            cpuPhysicalCores: sysctl.physicalCores ?? profile?.totalCores,
            cpuLogicalCores: sysctl.logicalCores,
            performanceCores: sysctl.performanceCores ?? profile?.performanceCores,
            efficiencyCores: sysctl.efficiencyCores ?? profile?.efficiencyCores,
            gpuName: gpu?.name,
            gpuCoreCount: appleGPUCores ?? (isAppleSilicon ? gpu?.coreCount : nil),
            memoryBytes: sysctl.memoryBytes ?? profile?.memoryBytes,
            memoryType: memoryType,
            serialNumber: profile?.serialNumber,
            osVersion: sysctl.osProductVersion ?? operatingSystemVersion(),
            osBuild: sysctl.osBuild,
            firmwareVersion: profile?.firmwareVersion
        )
    }

    static func battery(registry: BatteryInfo?, power: SPPowerSummary?) -> BatteryInfo {
        var info = registry ?? BatteryInfo(isPresent: power?.batteryPresent ?? false)
        if registry == nil, let power, power.batteryPresent == true {
            info.currentChargePercent = power.stateOfChargePercent
            info.isCharging = power.isCharging
            info.fullyCharged = power.fullyCharged
            info.externalPowerConnected = power.chargerConnected
        }
        guard let power else { return info }
        info.cycleCount = info.cycleCount ?? power.cycleCount
        info.condition = power.condition
        info.reportedMaxCapacityPercent = power.maximumCapacityPercent
        if power.chargerConnected == true {
            info.adapterWatts = info.adapterWatts ?? power.chargerWatts
            info.adapterName = info.adapterName ?? power.chargerName
        }
        return info
    }

    /// Attaches smartctl details to the matching drive, or the system_profiler verdict when smartctl is absent.
    static func storage(
        devices: [StorageDevice], bootVolume: VolumeInfo?, smartctlAvailable: Bool, smartctl: SMARTDetails?, smartctlDisk: String?
    ) -> StorageInfo {
        var attachedSmartctl = false
        let enriched = devices.map { device -> StorageDevice in
            var result = device
            if let smartctl, !attachedSmartctl, device.bsdName == smartctlDisk {
                result.smart = smartctl
                attachedSmartctl = true
            } else if let verdict = smartVerdict(device.smartStatus) {
                result.smart = SMARTDetails(overallPassed: verdict, source: "system_profiler")
            }
            return result
        }
        return StorageInfo(devices: enriched, bootVolume: bootVolume, smartctlAvailable: smartctlAvailable)
    }

    static func wifi(live: WiFiInfo?, profile: SPAirPortSummary?) -> WiFiInfo {
        var info = live ?? WiFiInfo(hardwarePresent: profile != nil)
        info.hardwarePresent = info.hardwarePresent || profile != nil
        info.interfaceName = info.interfaceName ?? profile?.interfaceName
        info.cardType = profile?.cardType
        info.isPoweredOn = info.isPoweredOn ?? profile?.isPoweredOn
        info.isAssociated = info.isAssociated ?? profile?.isAssociated
        return info
    }

    static func audioVideo(devices: [AudioDeviceSummary]?, cameras: [String]) -> AudioVideoInfo {
        guard let devices else { return AudioVideoInfo(cameras: cameras) }
        return AudioVideoInfo(
            outputDevices: devices.filter(\.hasOutput).map(\.name),
            inputDevices: devices.filter(\.hasInput).map(\.name),
            builtInSpeakersPresent: devices.contains { $0.isBuiltIn && $0.hasOutput },
            builtInMicrophonePresent: devices.contains { $0.isBuiltIn && $0.hasInput },
            cameras: cameras
        )
    }

    private static func smartVerdict(_ status: String?) -> Bool? {
        switch status?.lowercased() {
        case "verified": return true
        case "failing": return false
        default: return nil
        }
    }

    private static func operatingSystemVersion() -> String {
        let version = ProcessInfo.processInfo.operatingSystemVersion
        return "\(version.majorVersion).\(version.minorVersion).\(version.patchVersion)"
    }
}

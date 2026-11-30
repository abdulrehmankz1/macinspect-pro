import Foundation

/// Seven simulated MacBook Pro inspections covering every UI state and every purchase recommendation path.
public enum DemoProfiles {
    public static let simulatedNotice = "SIMULATED DATA — values come from a demo profile, not from this Mac."

    public static let all: [DemoProfile] = [
        macBookPro13_2017, macBookPro16_2019, macBookPro13_M1, macBookPro14_M1Pro,
        macBookPro16_M1Max, macBookPro14_M2Pro, macBookPro14_M3Pro
    ]

    public static func profile(id: String) -> DemoProfile? {
        all.first { $0.id == id }
    }

    // MARK: - 2017 Intel MacBook Pro 13" — worn battery and butterfly key fault

    static let macBookPro13_2017 = DemoProfile(
        id: "demo.mbp13-2017",
        title: "MacBook Pro 13\" (2017, Intel)",
        subtitle: "Heavily used: battery needs service, butterfly keyboard fault",
        snapshot: SystemSnapshot(
            hardware: HardwareInfo(
                modelIdentifier: "MacBookPro14,2", modelName: "MacBook Pro", modelNumber: "A1706",
                chipName: "Intel Core i5", isAppleSilicon: false, cpuBrand: "Intel(R) Core(TM) i5-7267U CPU @ 3.10GHz",
                cpuPhysicalCores: 2, cpuLogicalCores: 4, gpuName: "Intel Iris Plus Graphics 650",
                memoryBytes: gib(8), memoryType: "LPDDR3", serialNumber: "DEMO0000I17",
                osVersion: "13.7.1", osBuild: "22H221", firmwareVersion: "529.140.2.0.0"
            ),
            battery: BatteryInfo(
                isPresent: true, cycleCount: 1040, designCapacitymAh: 4314, maxCapacitymAh: 3062,
                reportedMaxCapacityPercent: 71, currentChargePercent: 64, condition: "Service Recommended",
                isCharging: true, externalPowerConnected: true, fullyCharged: false, temperatureCelsius: 33.4,
                voltageMillivolts: 12_140, adapterWatts: 61, adapterName: "61W USB-C Power Adapter",
                manufactureDate: Date(timeIntervalSince1970: 1_494_806_400) // Original pack, May 2017.
            ),
            storage: StorageInfo(
                devices: [StorageDevice(
                    name: "APPLE SSD AP0256J", model: "APPLE SSD AP0256J", capacityBytes: 251_000_193_024,
                    smartStatus: "Verified", isInternal: true, isSolidState: true, protocolName: "PCI-Express",
                    trimSupported: true, bsdName: "disk0"
                )],
                bootVolume: VolumeInfo(name: "Macintosh HD", totalBytes: 251_000_193_024, availableBytes: 88_400_000_000, fileSystem: "APFS")
            ),
            displays: [DisplayInfo(name: "Color LCD", isBuiltIn: true, pixelWidth: 2560, pixelHeight: 1600, refreshRateHz: 60, supportsEDR: false, displayType: "Built-in Retina LCD")],
            wifi: WiFiInfo(hardwarePresent: true, interfaceName: "en0", isPoweredOn: true, isAssociated: true, rssi: -58, noise: -92, transmitRateMbps: 585, phyMode: "802.11ac", band: "5 GHz", cardType: "Wi-Fi (0x14E4, 0x170)"),
            bluetooth: BluetoothInfo(hardwarePresent: true, isPoweredOn: true, chipset: "BCM_4350C2", firmwareVersion: "v68 c4560", connectedDeviceCount: 0, pairedDeviceCount: 2),
            ports: PortsInfo(thunderboltBusCount: 2, sdCardReaderPresent: false),
            thermal: ThermalInfo(thermalState: .nominal, fanReadingSupported: true, fans: [
                FanReading(index: 0, currentRPM: 2160, minRPM: 1200, maxRPM: 7200),
                FanReading(index: 1, currentRPM: 2080, minRPM: 1200, maxRPM: 7200)
            ], cpuSpeedLimitPercent: 100),
            security: SecurityInfo(
                sipEnabled: true, gatekeeperEnabled: true, fileVaultEnabled: false, activationLockEnabled: false,
                activationLockRaw: "Disabled", mdmEnrolled: false, depEnrolled: false, cloudConfigRecordPresent: false,
                configurationProfileCount: 0, remoteManagementEnabled: false, remoteLoginEnabled: false,
                screenSharingEnabled: false, secureBootPolicy: nil, hasSecureEnclaveChip: true
            ),
            audioVideo: standardAudioVideo(camera: "FaceTime HD Camera"),
            isSimulated: true,
            collectionErrors: [simulatedNotice, "Secure Boot policy is not available on Macs without a T2 chip (simulated)."]
        ),
        benchmarks: benchmarks(
            single: 610, multi: 1340, memory: 22.4, write: 1460, read: 2310, gpu: 590, stability: 88,
            gpuDevice: "Intel Iris Plus Graphics 650", unifiedMemory: true, workingSetGB: 1.5
        ),
        manualResults: manual(
            excluding: legacyPortsExcluded,
            overrides: [
                .keyboardKeys: Outcome(.fail, "E and Space register double presses; typical butterfly keyboard failure."),
                .displayUniformity: Outcome(.warning, "Light anti-reflective coating wear near the bottom edge."),
                .trackpadClicks: Outcome(.warning, "Click slightly loose in the top-left corner.")
            ]
        )
    )

    // MARK: - 2019 Intel MacBook Pro 16" — thermal throttling and a stuck pixel

    static let macBookPro16_2019 = DemoProfile(
        id: "demo.mbp16-2019",
        title: "MacBook Pro 16\" (2019, Intel)",
        subtitle: "Runs hot under load, one stuck pixel",
        snapshot: SystemSnapshot(
            hardware: HardwareInfo(
                modelIdentifier: "MacBookPro16,1", modelName: "MacBook Pro", modelNumber: "A2141",
                chipName: "Intel Core i7", isAppleSilicon: false, cpuBrand: "Intel(R) Core(TM) i7-9750H CPU @ 2.60GHz",
                cpuPhysicalCores: 6, cpuLogicalCores: 12, gpuName: "AMD Radeon Pro 5300M",
                memoryBytes: gib(16), memoryType: "DDR4", serialNumber: "DEMO0000I19",
                osVersion: "15.1.1", osBuild: "24B91", firmwareVersion: "2069.40.2.0.0 (iBridge: 22.16.10353.0.0,0)"
            ),
            battery: BatteryInfo(
                isPresent: true, cycleCount: 418, designCapacitymAh: 8790, maxCapacitymAh: 7690,
                reportedMaxCapacityPercent: 87, currentChargePercent: 91, condition: "Normal",
                isCharging: false, externalPowerConnected: true, fullyCharged: false, temperatureCelsius: 36.8,
                voltageMillivolts: 12_710, adapterWatts: 96, adapterName: "96W USB-C Power Adapter",
                manufactureDate: Date(timeIntervalSince1970: 1_571_616_000) // Original pack, October 2019.
            ),
            storage: StorageInfo(
                devices: [StorageDevice(
                    name: "APPLE SSD AP0512N", model: "APPLE SSD AP0512N", capacityBytes: 500_277_790_720,
                    smartStatus: "Verified", isInternal: true, isSolidState: true, protocolName: "PCI-Express",
                    trimSupported: true, bsdName: "disk0"
                )],
                bootVolume: VolumeInfo(name: "Macintosh HD", totalBytes: 500_277_790_720, availableBytes: 212_600_000_000, fileSystem: "APFS")
            ),
            displays: [DisplayInfo(name: "Color LCD", isBuiltIn: true, pixelWidth: 3072, pixelHeight: 1920, refreshRateHz: 60, supportsEDR: false, displayType: "Built-in Retina LCD")],
            wifi: WiFiInfo(hardwarePresent: true, interfaceName: "en0", isPoweredOn: true, isAssociated: true, rssi: -61, noise: -94, transmitRateMbps: 780, phyMode: "802.11ac", band: "5 GHz", cardType: "Wi-Fi (0x14E4, 0x7BF)"),
            bluetooth: BluetoothInfo(hardwarePresent: true, isPoweredOn: true, chipset: "BCM_4364B3", firmwareVersion: "v91 c4592", connectedDeviceCount: 1, pairedDeviceCount: 3),
            ports: PortsInfo(thunderboltBusCount: 2, connectedDevices: [ConnectedDevice(name: "USB-C Digital AV Multiport Adapter", bus: "USB", detail: "USB 3.1 Gen 1")], sdCardReaderPresent: false),
            thermal: ThermalInfo(thermalState: .fair, fanReadingSupported: true, fans: [
                FanReading(index: 0, currentRPM: 4310, minRPM: 1200, maxRPM: 5500),
                FanReading(index: 1, currentRPM: 4020, minRPM: 1200, maxRPM: 5100)
            ], cpuSpeedLimitPercent: 100),
            security: SecurityInfo(
                sipEnabled: true, gatekeeperEnabled: true, fileVaultEnabled: true, activationLockEnabled: false,
                activationLockRaw: "Disabled", mdmEnrolled: false, depEnrolled: false, cloudConfigRecordPresent: false,
                configurationProfileCount: 0, remoteManagementEnabled: false, remoteLoginEnabled: true,
                screenSharingEnabled: false, secureBootPolicy: "Full Security", hasSecureEnclaveChip: true
            ),
            audioVideo: standardAudioVideo(camera: "FaceTime HD Camera"),
            isSimulated: true,
            collectionErrors: [simulatedNotice]
        ),
        benchmarks: benchmarks(
            single: 760, multi: 4210, memory: 29.8, write: 2710, read: 2930, gpu: 2940, stability: 74,
            stabilityThermalEnd: .serious, gpuDevice: "AMD Radeon Pro 5300M", unifiedMemory: false, workingSetGB: 4
        ),
        manualResults: manual(
            excluding: legacyPortsExcluded,
            overrides: [
                .displayDeadPixels: Outcome(.warning, "One stuck green pixel near the upper-right corner."),
                .speakerRight: Outcome(.warning, "Slight rattle at maximum volume.")
            ]
        )
    )

    // MARK: - 2020 M1 MacBook Pro 13" — heavy SSD wear

    static let macBookPro13_M1 = DemoProfile(
        id: "demo.mbp13-m1",
        title: "MacBook Pro 13\" (2020, M1)",
        subtitle: "Healthy overall, heavy SSD wear from swap",
        snapshot: SystemSnapshot(
            hardware: HardwareInfo(
                modelIdentifier: "MacBookPro17,1", modelName: "MacBook Pro", modelNumber: "A2338",
                chipName: "Apple M1", isAppleSilicon: true, cpuBrand: "Apple M1",
                cpuPhysicalCores: 8, cpuLogicalCores: 8, performanceCores: 4, efficiencyCores: 4,
                gpuName: "Apple M1", gpuCoreCount: 8, memoryBytes: gib(8), memoryType: "LPDDR4X",
                serialNumber: "DEMO0000M1A", osVersion: "14.7.1", osBuild: "23H222", firmwareVersion: "11881.41.5"
            ),
            battery: BatteryInfo(
                isPresent: true, cycleCount: 612, designCapacitymAh: 5103, maxCapacitymAh: 4290,
                reportedMaxCapacityPercent: 84, currentChargePercent: 78, condition: "Normal",
                isCharging: false, externalPowerConnected: false, fullyCharged: false, temperatureCelsius: 29.6,
                voltageMillivolts: 12_480
            ),
            storage: StorageInfo(
                devices: [StorageDevice(
                    name: "APPLE SSD AP0256Q", model: "APPLE SSD AP0256Q", capacityBytes: 251_000_193_024,
                    smartStatus: "Verified", isInternal: true, isSolidState: true, protocolName: "Apple Fabric",
                    trimSupported: true, bsdName: "disk0",
                    smart: SMARTDetails(
                        overallPassed: true, percentageUsed: 41, availableSparePercent: 100, availableSpareThresholdPercent: 99,
                        mediaErrors: 0, errorLogEntries: 0, unsafeShutdowns: 47, powerOnHours: 6_215, powerCycles: 1_380,
                        dataWrittenBytes: 168_400_000_000_000, dataReadBytes: 201_900_000_000_000, criticalWarning: 0,
                        temperatureCelsius: 34, source: "smartctl 7.4"
                    )
                )],
                bootVolume: VolumeInfo(name: "Macintosh HD", totalBytes: 251_000_193_024, availableBytes: 19_800_000_000, fileSystem: "APFS"),
                smartctlAvailable: true
            ),
            displays: [DisplayInfo(name: "Color LCD", isBuiltIn: true, pixelWidth: 2560, pixelHeight: 1600, refreshRateHz: 60, supportsEDR: false, displayType: "Built-in Retina LCD")],
            wifi: WiFiInfo(hardwarePresent: true, interfaceName: "en0", isPoweredOn: true, isAssociated: true, rssi: -52, noise: -95, transmitRateMbps: 1200, phyMode: "802.11ax", band: "5 GHz", cardType: "Wi-Fi (0x14E4, 0x4378)"),
            bluetooth: BluetoothInfo(hardwarePresent: true, isPoweredOn: true, chipset: "BCM_4378", firmwareVersion: "21.1.452.1150", connectedDeviceCount: 0, pairedDeviceCount: 1),
            ports: PortsInfo(thunderboltBusCount: 2, sdCardReaderPresent: false),
            thermal: ThermalInfo(thermalState: .nominal, fanReadingSupported: true, fans: [FanReading(index: 0, currentRPM: 0, minRPM: 1200, maxRPM: 7200)]),
            security: SecurityInfo(
                sipEnabled: true, gatekeeperEnabled: true, fileVaultEnabled: true, activationLockEnabled: false,
                activationLockRaw: "Disabled", mdmEnrolled: false, depEnrolled: false, cloudConfigRecordPresent: false,
                configurationProfileCount: 0, remoteManagementEnabled: false, remoteLoginEnabled: false,
                screenSharingEnabled: false, secureBootPolicy: "Full Security", hasSecureEnclaveChip: true
            ),
            audioVideo: standardAudioVideo(camera: "FaceTime HD Camera"),
            isSimulated: true,
            collectionErrors: [simulatedNotice]
        ),
        benchmarks: benchmarks(
            single: 805, multi: 4080, memory: 58.6, write: 1890, read: 2760, gpu: 2080, stability: 97,
            gpuDevice: "Apple M1", unifiedMemory: true, workingSetGB: 5.3
        ),
        manualResults: manual(
            excluding: legacyPortsExcluded,
            overrides: [
                .trackpadClicks: Outcome(.warning, "Bottom-left click feels softer than the rest of the surface.")
            ]
        )
    )

    // MARK: - 2021 M1 Pro MacBook Pro 14" — Activation Lock unknown, manual tests pending

    static let macBookPro14_M1Pro = DemoProfile(
        id: "demo.mbp14-m1pro",
        title: "MacBook Pro 14\" (2021, M1 Pro)",
        subtitle: "Activation Lock unconfirmed, manual checks still pending",
        snapshot: SystemSnapshot(
            hardware: HardwareInfo(
                modelIdentifier: "MacBookPro18,3", modelName: "MacBook Pro", modelNumber: "A2442",
                chipName: "Apple M1 Pro", isAppleSilicon: true, cpuBrand: "Apple M1 Pro",
                cpuPhysicalCores: 8, cpuLogicalCores: 8, performanceCores: 6, efficiencyCores: 2,
                gpuName: "Apple M1 Pro", gpuCoreCount: 14, memoryBytes: gib(16), memoryType: "LPDDR5",
                serialNumber: "DEMO0000M1P", osVersion: "15.1", osBuild: "24B83", firmwareVersion: "11881.41.5"
            ),
            battery: BatteryInfo(
                isPresent: true, cycleCount: 214, designCapacitymAh: 6249, maxCapacitymAh: 5750,
                reportedMaxCapacityPercent: 92, currentChargePercent: 56, condition: "Normal",
                isCharging: true, externalPowerConnected: true, fullyCharged: false, temperatureCelsius: 30.9,
                voltageMillivolts: 12_390, adapterWatts: 67, adapterName: "67W USB-C Power Adapter"
            ),
            storage: StorageInfo(
                devices: [StorageDevice(
                    name: "APPLE SSD AP0512R", model: "APPLE SSD AP0512R", capacityBytes: 494_384_795_648,
                    smartStatus: "Verified", isInternal: true, isSolidState: true, protocolName: "Apple Fabric",
                    trimSupported: true, bsdName: "disk0"
                )],
                bootVolume: VolumeInfo(name: "Macintosh HD", totalBytes: 494_384_795_648, availableBytes: 301_200_000_000, fileSystem: "APFS")
            ),
            displays: [DisplayInfo(name: "Color LCD", isBuiltIn: true, pixelWidth: 3024, pixelHeight: 1964, refreshRateHz: 120, supportsEDR: true, displayType: "Built-in Liquid Retina XDR Display")],
            wifi: WiFiInfo(hardwarePresent: true, interfaceName: "en0", isPoweredOn: true, isAssociated: true, rssi: -49, noise: -94, transmitRateMbps: 1200, phyMode: "802.11ax", band: "5 GHz", cardType: "Wi-Fi (0x14E4, 0x4387)"),
            bluetooth: BluetoothInfo(hardwarePresent: true, isPoweredOn: true, chipset: "BCM_4387", firmwareVersion: "22.1.534.2263", connectedDeviceCount: 0, pairedDeviceCount: 0),
            ports: PortsInfo(thunderboltBusCount: 3, sdCardReaderPresent: true),
            thermal: ThermalInfo(thermalState: .nominal, fanReadingSupported: true, fans: [
                FanReading(index: 0, currentRPM: 0, minRPM: 1200, maxRPM: 5800),
                FanReading(index: 1, currentRPM: 0, minRPM: 1200, maxRPM: 5800)
            ]),
            security: SecurityInfo(
                sipEnabled: true, gatekeeperEnabled: true, fileVaultEnabled: false, activationLockEnabled: nil,
                activationLockRaw: nil, mdmEnrolled: false, depEnrolled: false, cloudConfigRecordPresent: false,
                configurationProfileCount: 0, remoteManagementEnabled: false, remoteLoginEnabled: false,
                screenSharingEnabled: false, secureBootPolicy: nil, hasSecureEnclaveChip: true
            ),
            audioVideo: standardAudioVideo(camera: "FaceTime HD Camera"),
            isSimulated: true,
            collectionErrors: [
                simulatedNotice,
                "Activation Lock status was not reported by system_profiler (simulated).",
                "Secure Boot policy requires Recovery to read (simulated)."
            ]
        ),
        benchmarks: benchmarks(
            single: 830, multi: 5640, memory: 108.5, write: 4380, read: 5170, gpu: 3910, stability: 99,
            gpuDevice: "Apple M1 Pro", unifiedMemory: true, workingSetGB: 10.7
        ),
        manualResults: manual(
            excluding: [],
            completedOnly: [
                .displayColors, .displayDeadPixels, .displayUniformity, .displayBrightness,
                .keyboardKeys, .keyboardBacklight, .trackpadPointer
            ]
        )
    )

    // MARK: - 2021 M1 Max MacBook Pro 16" — enrolled in MDM through DEP

    static let macBookPro16_M1Max = DemoProfile(
        id: "demo.mbp16-m1max",
        title: "MacBook Pro 16\" (2021, M1 Max)",
        subtitle: "Excellent hardware, still managed by an organization (MDM + DEP)",
        snapshot: SystemSnapshot(
            hardware: HardwareInfo(
                modelIdentifier: "MacBookPro18,2", modelName: "MacBook Pro", modelNumber: "A2485",
                chipName: "Apple M1 Max", isAppleSilicon: true, cpuBrand: "Apple M1 Max",
                cpuPhysicalCores: 10, cpuLogicalCores: 10, performanceCores: 8, efficiencyCores: 2,
                gpuName: "Apple M1 Max", gpuCoreCount: 32, memoryBytes: gib(64), memoryType: "LPDDR5",
                serialNumber: "DEMO0000M1X", osVersion: "14.6.1", osBuild: "23G93", firmwareVersion: "10151.140.19"
            ),
            battery: BatteryInfo(
                isPresent: true, cycleCount: 156, designCapacitymAh: 8693, maxCapacitymAh: 8170,
                reportedMaxCapacityPercent: 94, currentChargePercent: 100, condition: "Normal",
                isCharging: false, externalPowerConnected: true, fullyCharged: true, temperatureCelsius: 31.2,
                voltageMillivolts: 13_020, adapterWatts: 140, adapterName: "140W USB-C Power Adapter"
            ),
            storage: StorageInfo(
                devices: [StorageDevice(
                    name: "APPLE SSD AP2048R", model: "APPLE SSD AP2048R", capacityBytes: 1_995_218_165_760,
                    smartStatus: "Verified", isInternal: true, isSolidState: true, protocolName: "Apple Fabric",
                    trimSupported: true, bsdName: "disk0"
                )],
                bootVolume: VolumeInfo(name: "Macintosh HD", totalBytes: 1_995_218_165_760, availableBytes: 1_402_000_000_000, fileSystem: "APFS")
            ),
            displays: [DisplayInfo(name: "Color LCD", isBuiltIn: true, pixelWidth: 3456, pixelHeight: 2234, refreshRateHz: 120, supportsEDR: true, displayType: "Built-in Liquid Retina XDR Display")],
            wifi: WiFiInfo(hardwarePresent: true, interfaceName: "en0", isPoweredOn: true, isAssociated: true, rssi: -55, noise: -93, transmitRateMbps: 1100, phyMode: "802.11ax", band: "5 GHz", cardType: "Wi-Fi (0x14E4, 0x4387)"),
            bluetooth: BluetoothInfo(hardwarePresent: true, isPoweredOn: true, chipset: "BCM_4387", firmwareVersion: "22.1.534.2263", connectedDeviceCount: 1, pairedDeviceCount: 2),
            ports: PortsInfo(thunderboltBusCount: 3, connectedDevices: [ConnectedDevice(name: "Studio Display", bus: "Thunderbolt", detail: "40 Gb/s")], sdCardReaderPresent: true, externalDisplayCount: 1),
            thermal: ThermalInfo(thermalState: .nominal, fanReadingSupported: true, fans: [
                FanReading(index: 0, currentRPM: 1210, minRPM: 1200, maxRPM: 5700),
                FanReading(index: 1, currentRPM: 1205, minRPM: 1200, maxRPM: 5700)
            ]),
            security: SecurityInfo(
                sipEnabled: true, gatekeeperEnabled: true, fileVaultEnabled: true, activationLockEnabled: false,
                activationLockRaw: "Disabled", mdmEnrolled: true, depEnrolled: true, cloudConfigRecordPresent: true,
                configurationProfileCount: 3,
                profileNames: ["Northwind Labs MDM Enrollment", "Northwind Labs Wi-Fi", "Northwind Labs Root CA"],
                remoteManagementEnabled: true, remoteLoginEnabled: true, screenSharingEnabled: true,
                secureBootPolicy: "Full Security", hasSecureEnclaveChip: true
            ),
            audioVideo: standardAudioVideo(camera: "FaceTime HD Camera"),
            isSimulated: true,
            collectionErrors: [simulatedNotice]
        ),
        benchmarks: benchmarks(
            single: 832, multi: 7380, memory: 121.3, write: 6040, read: 5520, gpu: 8760, stability: 99,
            gpuDevice: "Apple M1 Max", unifiedMemory: true, workingSetGB: 48
        ),
        manualResults: manual(excluding: [])
    )

    // MARK: - 2023 M2 Pro MacBook Pro 14" — clean

    static let macBookPro14_M2Pro = DemoProfile(
        id: "demo.mbp14-m2pro",
        title: "MacBook Pro 14\" (2023, M2 Pro)",
        subtitle: "Clean: every automatic and manual check passed",
        snapshot: SystemSnapshot(
            hardware: HardwareInfo(
                modelIdentifier: "Mac14,9", modelName: "MacBook Pro", modelNumber: "A2779",
                chipName: "Apple M2 Pro", isAppleSilicon: true, cpuBrand: "Apple M2 Pro",
                cpuPhysicalCores: 10, cpuLogicalCores: 10, performanceCores: 6, efficiencyCores: 4,
                gpuName: "Apple M2 Pro", gpuCoreCount: 16, memoryBytes: gib(16), memoryType: "LPDDR5",
                serialNumber: "DEMO0000M2P", osVersion: "15.2", osBuild: "24C101", firmwareVersion: "11881.61.3"
            ),
            battery: BatteryInfo(
                isPresent: true, cycleCount: 58, designCapacitymAh: 6075, maxCapacitymAh: 6010,
                reportedMaxCapacityPercent: 99, currentChargePercent: 83, condition: "Normal",
                isCharging: true, externalPowerConnected: true, fullyCharged: false, temperatureCelsius: 29.8,
                voltageMillivolts: 12_610, adapterWatts: 96, adapterName: "96W USB-C Power Adapter"
            ),
            storage: StorageInfo(
                devices: [StorageDevice(
                    name: "APPLE SSD AP0512Z", model: "APPLE SSD AP0512Z", capacityBytes: 494_384_795_648,
                    smartStatus: "Verified", isInternal: true, isSolidState: true, protocolName: "Apple Fabric",
                    trimSupported: true, bsdName: "disk0"
                )],
                bootVolume: VolumeInfo(name: "Macintosh HD", totalBytes: 494_384_795_648, availableBytes: 455_100_000_000, fileSystem: "APFS")
            ),
            displays: [DisplayInfo(name: "Color LCD", isBuiltIn: true, pixelWidth: 3024, pixelHeight: 1964, refreshRateHz: 120, supportsEDR: true, displayType: "Built-in Liquid Retina XDR Display")],
            wifi: WiFiInfo(hardwarePresent: true, interfaceName: "en0", isPoweredOn: true, isAssociated: true, rssi: -47, noise: -95, transmitRateMbps: 1441, phyMode: "802.11ax", band: "6 GHz", cardType: "Wi-Fi (0x14E4, 0x4388)"),
            bluetooth: BluetoothInfo(hardwarePresent: true, isPoweredOn: true, chipset: "BCM_4388", firmwareVersion: "22.5.541.2690", connectedDeviceCount: 1, pairedDeviceCount: 1),
            ports: PortsInfo(thunderboltBusCount: 3, sdCardReaderPresent: true),
            // Fans read just after the benchmark run, still at minimum speed.
            thermal: ThermalInfo(thermalState: .nominal, fanReadingSupported: true, fans: [
                FanReading(index: 0, currentRPM: 1215, minRPM: 1200, maxRPM: 6000),
                FanReading(index: 1, currentRPM: 1210, minRPM: 1200, maxRPM: 6000)
            ]),
            security: SecurityInfo(
                sipEnabled: true, gatekeeperEnabled: true, fileVaultEnabled: false, activationLockEnabled: false,
                activationLockRaw: "Disabled", mdmEnrolled: false, depEnrolled: false, cloudConfigRecordPresent: false,
                configurationProfileCount: 0, remoteManagementEnabled: false, remoteLoginEnabled: false,
                screenSharingEnabled: false, secureBootPolicy: "Full Security", hasSecureEnclaveChip: true
            ),
            audioVideo: standardAudioVideo(camera: "1080p FaceTime HD Camera"),
            isSimulated: true,
            collectionErrors: [simulatedNotice]
        ),
        benchmarks: benchmarks(
            single: 905, multi: 7210, memory: 114.8, write: 3120, read: 2980, gpu: 5180, stability: 99,
            gpuDevice: "Apple M2 Pro", unifiedMemory: true, workingSetGB: 10.7
        ),
        manualResults: manual(excluding: [])
    )

    // MARK: - 2023 M3 Pro MacBook Pro 14" — Activation Lock still enabled

    static let macBookPro14_M3Pro = DemoProfile(
        id: "demo.mbp14-m3pro",
        title: "MacBook Pro 14\" (2023, M3 Pro)",
        subtitle: "Nearly new, but Find My / Activation Lock is still on",
        snapshot: SystemSnapshot(
            hardware: HardwareInfo(
                modelIdentifier: "Mac15,6", modelName: "MacBook Pro", modelNumber: "A2992",
                chipName: "Apple M3 Pro", isAppleSilicon: true, cpuBrand: "Apple M3 Pro",
                cpuPhysicalCores: 11, cpuLogicalCores: 11, performanceCores: 5, efficiencyCores: 6,
                gpuName: "Apple M3 Pro", gpuCoreCount: 14, memoryBytes: gib(18), memoryType: "LPDDR5",
                serialNumber: "DEMO0000M3P", osVersion: "15.1.1", osBuild: "24B91", firmwareVersion: "11881.41.5"
            ),
            battery: BatteryInfo(
                isPresent: true, cycleCount: 64, designCapacitymAh: 6249, maxCapacitymAh: 6270,
                reportedMaxCapacityPercent: 100, currentChargePercent: 95, condition: "Normal",
                isCharging: false, externalPowerConnected: true, fullyCharged: false, temperatureCelsius: 28.7,
                voltageMillivolts: 12_880, adapterWatts: 70, adapterName: "70W USB-C Power Adapter"
            ),
            storage: StorageInfo(
                devices: [StorageDevice(
                    name: "APPLE SSD AP0512Z", model: "APPLE SSD AP0512Z", capacityBytes: 494_384_795_648,
                    smartStatus: "Verified", isInternal: true, isSolidState: true, protocolName: "Apple Fabric",
                    trimSupported: true, bsdName: "disk0"
                )],
                bootVolume: VolumeInfo(name: "Macintosh HD", totalBytes: 494_384_795_648, availableBytes: 420_700_000_000, fileSystem: "APFS")
            ),
            displays: [DisplayInfo(name: "Color LCD", isBuiltIn: true, pixelWidth: 3024, pixelHeight: 1964, refreshRateHz: 120, supportsEDR: true, displayType: "Built-in Liquid Retina XDR Display")],
            wifi: WiFiInfo(hardwarePresent: true, interfaceName: "en0", isPoweredOn: true, isAssociated: true, rssi: -50, noise: -96, transmitRateMbps: 1441, phyMode: "802.11ax", band: "6 GHz", cardType: "Wi-Fi (0x14E4, 0x4388)"),
            bluetooth: BluetoothInfo(hardwarePresent: true, isPoweredOn: true, chipset: "BCM_4388", firmwareVersion: "23.1.229.3201", connectedDeviceCount: 0, pairedDeviceCount: 1),
            ports: PortsInfo(thunderboltBusCount: 3, sdCardReaderPresent: true),
            thermal: ThermalInfo(thermalState: .nominal, fanReadingSupported: true, fans: [FanReading(index: 0, currentRPM: 0, minRPM: 1200, maxRPM: 5900)]),
            security: SecurityInfo(
                sipEnabled: true, gatekeeperEnabled: true, fileVaultEnabled: true, activationLockEnabled: true,
                activationLockRaw: "Enabled", mdmEnrolled: false, depEnrolled: false, cloudConfigRecordPresent: false,
                configurationProfileCount: 0, remoteManagementEnabled: false, remoteLoginEnabled: false,
                screenSharingEnabled: false, secureBootPolicy: "Full Security", hasSecureEnclaveChip: true
            ),
            audioVideo: standardAudioVideo(camera: "1080p FaceTime HD Camera"),
            isSimulated: true,
            collectionErrors: [simulatedNotice]
        ),
        benchmarks: benchmarks(
            single: 1010, multi: 7620, memory: 104.6, write: 3640, read: 3270, gpu: 5560, stability: 98,
            gpuDevice: "Apple M3 Pro", unifiedMemory: true, workingSetGB: 13.4
        ),
        manualResults: manual(excluding: [])
    )

    // MARK: - Builders

    struct Outcome {
        let status: TestStatus
        let notes: String?

        init(_ status: TestStatus, _ notes: String? = nil) {
            self.status = status
            self.notes = notes
        }
    }

    static let legacyPortsExcluded: Set<ManualTestID> = [.portHDMI, .portSDCard, .portMagSafe]

    static func gib(_ value: UInt64) -> UInt64 { value * 1_073_741_824 }

    static func standardAudioVideo(camera: String) -> AudioVideoInfo {
        AudioVideoInfo(
            outputDevices: ["MacBook Pro Speakers"], inputDevices: ["MacBook Pro Microphone"],
            builtInSpeakersPresent: true, builtInMicrophonePresent: true, cameras: [camera]
        )
    }

    /// Manual outcomes default to PASS; `completedOnly` leaves every other applicable test pending.
    static func manual(
        excluding excluded: Set<ManualTestID>,
        overrides: [ManualTestID: Outcome] = [:],
        completedOnly: Set<ManualTestID>? = nil
    ) -> [CheckResult] {
        ManualTestID.allCases.compactMap { test -> CheckResult? in
            guard !excluded.contains(test) else { return nil }
            if let completedOnly, !completedOnly.contains(test) { return nil }
            let outcome = overrides[test] ?? Outcome(.pass)
            return ManualResultFactory.make(test, status: outcome.status, notes: outcome.notes, isSimulated: true)
        }
    }

    static func benchmarks(
        single: Double, multi: Double, memory: Double, write: Double, read: Double, gpu: Double, stability: Double,
        stabilityThermalEnd: ThermalLevel = .nominal, gpuDevice: String, unifiedMemory: Bool, workingSetGB: Double
    ) -> [BenchmarkResult] {
        let simulated = "SIMULATED DATA"
        let duration = 8.0
        func result(_ kind: BenchmarkKind, _ value: Double, _ unit: String, _ samples: [Double], _ notes: [String],
                    thermalEnd: ThermalLevel = .nominal) -> BenchmarkResult {
            BenchmarkResult(
                kind: kind, value: value, unit: unit, durationSeconds: duration, samples: samples,
                thermalStart: .nominal, thermalEnd: thermalEnd, notes: [simulated] + notes, isSimulated: true
            )
        }
        let decay = stability / 100
        let stabilitySamples = (0..<16).map { index -> Double in
            let progress = Double(index) / 15
            return multi * (1 - (1 - decay) * min(1, progress * 1.4)) * wobble(index)
        }
        return [
            result(.cpuSingleCore, single, CPUWorkload.unit, steady(single), ["Score = millions of xorshift64 + FMA operations per second."]),
            result(.cpuMultiCore, multi, CPUWorkload.unit, steady(multi), ["Score = millions of xorshift64 + FMA operations per second."]),
            result(.memoryBandwidth, memory, "GB/s", steady(memory), ["GB/s counts bytes read plus bytes written."]),
            result(.diskWrite, write, "MB/s", steady(write), ["Wrote 512 MB sequentially in 8 MB chunks with caching disabled."]),
            result(.diskRead, read, "MB/s", steady(read), ["Read 512 MB sequentially in 8 MB chunks with caching disabled."]),
            result(.gpuMetal, gpu, "GFLOPS", steady(gpu), [
                "Metal correctness check passed",
                "Device: \(gpuDevice)",
                "Unified memory: \(unifiedMemory ? "yes" : "no")",
                "Recommended max working set: \(String(format: "%.1f", workingSetGB)) GB"
            ]),
            result(.stability, stability, "% sustained", stabilitySamples,
                   ["Samples are per-interval multi-core throughput (\(CPUWorkload.unit))."], thermalEnd: stabilityThermalEnd)
        ]
    }

    static func steady(_ value: Double) -> [Double] {
        (0..<16).map { value * wobble($0) }
    }

    static func wobble(_ index: Int) -> Double {
        1 + 0.015 * sin(Double(index) * 1.7)
    }
}

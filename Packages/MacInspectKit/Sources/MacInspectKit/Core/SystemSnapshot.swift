import Foundation

// Raw facts collected from the machine (or a demo profile). `nil` always means "not available", never zero/false.

public struct HardwareInfo: Codable, Sendable, Hashable {
    public var modelIdentifier: String?
    public var modelName: String?
    public var modelNumber: String?
    public var chipName: String?
    public var isAppleSilicon: Bool
    public var cpuBrand: String?
    public var cpuPhysicalCores: Int?
    public var cpuLogicalCores: Int?
    public var performanceCores: Int?
    public var efficiencyCores: Int?
    public var gpuName: String?
    public var gpuCoreCount: Int?
    public var memoryBytes: UInt64?
    public var memoryType: String?
    public var serialNumber: String?
    public var osVersion: String?
    public var osBuild: String?
    public var firmwareVersion: String?

    public init(
        modelIdentifier: String? = nil, modelName: String? = nil, modelNumber: String? = nil, chipName: String? = nil,
        isAppleSilicon: Bool = false, cpuBrand: String? = nil, cpuPhysicalCores: Int? = nil, cpuLogicalCores: Int? = nil,
        performanceCores: Int? = nil, efficiencyCores: Int? = nil, gpuName: String? = nil, gpuCoreCount: Int? = nil,
        memoryBytes: UInt64? = nil, memoryType: String? = nil, serialNumber: String? = nil, osVersion: String? = nil,
        osBuild: String? = nil, firmwareVersion: String? = nil
    ) {
        self.modelIdentifier = modelIdentifier; self.modelName = modelName; self.modelNumber = modelNumber
        self.chipName = chipName; self.isAppleSilicon = isAppleSilicon; self.cpuBrand = cpuBrand
        self.cpuPhysicalCores = cpuPhysicalCores; self.cpuLogicalCores = cpuLogicalCores
        self.performanceCores = performanceCores; self.efficiencyCores = efficiencyCores
        self.gpuName = gpuName; self.gpuCoreCount = gpuCoreCount; self.memoryBytes = memoryBytes
        self.memoryType = memoryType; self.serialNumber = serialNumber; self.osVersion = osVersion
        self.osBuild = osBuild; self.firmwareVersion = firmwareVersion
    }
}

public struct BatteryInfo: Codable, Sendable, Hashable {
    public var isPresent: Bool
    public var cycleCount: Int?
    public var designCapacitymAh: Int?
    /// Raw full-charge capacity in mAh (AppleRawMaxCapacity on Apple Silicon, MaxCapacity on Intel).
    public var maxCapacitymAh: Int?
    /// macOS-reported "Maximum Capacity" percentage when exposed (macOS 12+ on most models).
    public var reportedMaxCapacityPercent: Int?
    public var currentChargePercent: Int?
    /// e.g. "Normal", "Service Recommended".
    public var condition: String?
    public var isCharging: Bool?
    public var externalPowerConnected: Bool?
    public var fullyCharged: Bool?
    public var temperatureCelsius: Double?
    public var voltageMillivolts: Int?
    public var adapterWatts: Int?
    public var adapterName: String?
    /// Battery pack manufacture date when the gauge reports it.
    public var manufactureDate: Date?

    public init(
        isPresent: Bool = false, cycleCount: Int? = nil, designCapacitymAh: Int? = nil, maxCapacitymAh: Int? = nil,
        reportedMaxCapacityPercent: Int? = nil, currentChargePercent: Int? = nil, condition: String? = nil,
        isCharging: Bool? = nil, externalPowerConnected: Bool? = nil, fullyCharged: Bool? = nil,
        temperatureCelsius: Double? = nil, voltageMillivolts: Int? = nil, adapterWatts: Int? = nil, adapterName: String? = nil,
        manufactureDate: Date? = nil
    ) {
        self.isPresent = isPresent; self.cycleCount = cycleCount; self.designCapacitymAh = designCapacitymAh
        self.maxCapacitymAh = maxCapacitymAh; self.reportedMaxCapacityPercent = reportedMaxCapacityPercent
        self.currentChargePercent = currentChargePercent; self.condition = condition; self.isCharging = isCharging
        self.externalPowerConnected = externalPowerConnected; self.fullyCharged = fullyCharged
        self.temperatureCelsius = temperatureCelsius; self.voltageMillivolts = voltageMillivolts
        self.adapterWatts = adapterWatts; self.adapterName = adapterName; self.manufactureDate = manufactureDate
    }
}

public struct SMARTDetails: Codable, Sendable, Hashable {
    public var overallPassed: Bool?
    public var percentageUsed: Int?
    public var availableSparePercent: Int?
    public var availableSpareThresholdPercent: Int?
    public var mediaErrors: Int?
    public var errorLogEntries: Int?
    public var unsafeShutdowns: Int?
    public var powerOnHours: Int?
    public var powerCycles: Int?
    public var dataWrittenBytes: UInt64?
    public var dataReadBytes: UInt64?
    public var criticalWarning: Int?
    public var temperatureCelsius: Int?
    /// Where the data came from, e.g. "smartctl 7.4" or "system_profiler".
    public var source: String

    public init(
        overallPassed: Bool? = nil, percentageUsed: Int? = nil, availableSparePercent: Int? = nil,
        availableSpareThresholdPercent: Int? = nil, mediaErrors: Int? = nil, errorLogEntries: Int? = nil,
        unsafeShutdowns: Int? = nil, powerOnHours: Int? = nil, powerCycles: Int? = nil, dataWrittenBytes: UInt64? = nil,
        dataReadBytes: UInt64? = nil, criticalWarning: Int? = nil, temperatureCelsius: Int? = nil, source: String
    ) {
        self.overallPassed = overallPassed; self.percentageUsed = percentageUsed
        self.availableSparePercent = availableSparePercent; self.availableSpareThresholdPercent = availableSpareThresholdPercent
        self.mediaErrors = mediaErrors; self.errorLogEntries = errorLogEntries; self.unsafeShutdowns = unsafeShutdowns
        self.powerOnHours = powerOnHours; self.powerCycles = powerCycles; self.dataWrittenBytes = dataWrittenBytes
        self.dataReadBytes = dataReadBytes; self.criticalWarning = criticalWarning
        self.temperatureCelsius = temperatureCelsius; self.source = source
    }
}

public struct StorageDevice: Codable, Sendable, Hashable {
    public var name: String
    public var model: String?
    public var capacityBytes: UInt64?
    /// system_profiler "smart_status", e.g. "Verified", "Failing", "Not Supported".
    public var smartStatus: String?
    public var isInternal: Bool?
    public var isSolidState: Bool?
    public var protocolName: String?
    public var trimSupported: Bool?
    public var bsdName: String?
    public var smart: SMARTDetails?

    public init(
        name: String, model: String? = nil, capacityBytes: UInt64? = nil, smartStatus: String? = nil,
        isInternal: Bool? = nil, isSolidState: Bool? = nil, protocolName: String? = nil, trimSupported: Bool? = nil,
        bsdName: String? = nil, smart: SMARTDetails? = nil
    ) {
        self.name = name; self.model = model; self.capacityBytes = capacityBytes; self.smartStatus = smartStatus
        self.isInternal = isInternal; self.isSolidState = isSolidState; self.protocolName = protocolName
        self.trimSupported = trimSupported; self.bsdName = bsdName; self.smart = smart
    }
}

public struct VolumeInfo: Codable, Sendable, Hashable {
    public var name: String
    public var totalBytes: UInt64
    public var availableBytes: UInt64
    public var fileSystem: String?

    public init(name: String, totalBytes: UInt64, availableBytes: UInt64, fileSystem: String? = nil) {
        self.name = name; self.totalBytes = totalBytes; self.availableBytes = availableBytes; self.fileSystem = fileSystem
    }
}

public struct StorageInfo: Codable, Sendable, Hashable {
    public var devices: [StorageDevice]
    public var bootVolume: VolumeInfo?
    public var smartctlAvailable: Bool

    public init(devices: [StorageDevice] = [], bootVolume: VolumeInfo? = nil, smartctlAvailable: Bool = false) {
        self.devices = devices; self.bootVolume = bootVolume; self.smartctlAvailable = smartctlAvailable
    }
}

public struct DisplayInfo: Codable, Sendable, Hashable {
    public var name: String
    public var isBuiltIn: Bool
    public var pixelWidth: Int?
    public var pixelHeight: Int?
    public var refreshRateHz: Double?
    public var supportsEDR: Bool?
    public var displayType: String?

    public init(
        name: String, isBuiltIn: Bool, pixelWidth: Int? = nil, pixelHeight: Int? = nil,
        refreshRateHz: Double? = nil, supportsEDR: Bool? = nil, displayType: String? = nil
    ) {
        self.name = name; self.isBuiltIn = isBuiltIn; self.pixelWidth = pixelWidth; self.pixelHeight = pixelHeight
        self.refreshRateHz = refreshRateHz; self.supportsEDR = supportsEDR; self.displayType = displayType
    }
}

public struct WiFiInfo: Codable, Sendable, Hashable {
    public var hardwarePresent: Bool
    public var interfaceName: String?
    public var isPoweredOn: Bool?
    public var isAssociated: Bool?
    public var rssi: Int?
    public var noise: Int?
    public var transmitRateMbps: Double?
    public var phyMode: String?
    public var band: String?
    public var cardType: String?

    public init(
        hardwarePresent: Bool = false, interfaceName: String? = nil, isPoweredOn: Bool? = nil, isAssociated: Bool? = nil,
        rssi: Int? = nil, noise: Int? = nil, transmitRateMbps: Double? = nil, phyMode: String? = nil,
        band: String? = nil, cardType: String? = nil
    ) {
        self.hardwarePresent = hardwarePresent; self.interfaceName = interfaceName; self.isPoweredOn = isPoweredOn
        self.isAssociated = isAssociated; self.rssi = rssi; self.noise = noise; self.transmitRateMbps = transmitRateMbps
        self.phyMode = phyMode; self.band = band; self.cardType = cardType
    }
}

public struct BluetoothInfo: Codable, Sendable, Hashable {
    public var hardwarePresent: Bool
    public var isPoweredOn: Bool?
    public var chipset: String?
    public var firmwareVersion: String?
    public var connectedDeviceCount: Int?
    public var pairedDeviceCount: Int?

    public init(
        hardwarePresent: Bool = false, isPoweredOn: Bool? = nil, chipset: String? = nil, firmwareVersion: String? = nil,
        connectedDeviceCount: Int? = nil, pairedDeviceCount: Int? = nil
    ) {
        self.hardwarePresent = hardwarePresent; self.isPoweredOn = isPoweredOn; self.chipset = chipset
        self.firmwareVersion = firmwareVersion; self.connectedDeviceCount = connectedDeviceCount
        self.pairedDeviceCount = pairedDeviceCount
    }
}

public struct ConnectedDevice: Codable, Sendable, Hashable {
    public var name: String
    public var bus: String
    public var detail: String?

    public init(name: String, bus: String, detail: String? = nil) {
        self.name = name; self.bus = bus; self.detail = detail
    }
}

public struct PortsInfo: Codable, Sendable, Hashable {
    public var thunderboltBusCount: Int?
    public var connectedDevices: [ConnectedDevice]
    public var sdCardReaderPresent: Bool?
    public var externalDisplayCount: Int

    public init(
        thunderboltBusCount: Int? = nil, connectedDevices: [ConnectedDevice] = [],
        sdCardReaderPresent: Bool? = nil, externalDisplayCount: Int = 0
    ) {
        self.thunderboltBusCount = thunderboltBusCount; self.connectedDevices = connectedDevices
        self.sdCardReaderPresent = sdCardReaderPresent; self.externalDisplayCount = externalDisplayCount
    }
}

public enum ThermalLevel: String, Codable, Sendable, Hashable {
    case nominal, fair, serious, critical, unknown
}

public struct FanReading: Codable, Sendable, Hashable {
    public var index: Int
    public var currentRPM: Double
    public var minRPM: Double?
    public var maxRPM: Double?

    public init(index: Int, currentRPM: Double, minRPM: Double? = nil, maxRPM: Double? = nil) {
        self.index = index; self.currentRPM = currentRPM; self.minRPM = minRPM; self.maxRPM = maxRPM
    }
}

public struct ThermalInfo: Codable, Sendable, Hashable {
    public var thermalState: ThermalLevel
    /// True when the SMC could be queried; fan count of 0 then means a fanless design.
    public var fanReadingSupported: Bool
    public var fans: [FanReading]
    /// Intel `pmset -g therm` CPU_Speed_Limit; nil on Apple Silicon.
    public var cpuSpeedLimitPercent: Int?

    public init(
        thermalState: ThermalLevel = .unknown, fanReadingSupported: Bool = false,
        fans: [FanReading] = [], cpuSpeedLimitPercent: Int? = nil
    ) {
        self.thermalState = thermalState; self.fanReadingSupported = fanReadingSupported
        self.fans = fans; self.cpuSpeedLimitPercent = cpuSpeedLimitPercent
    }
}

public struct SecurityInfo: Codable, Sendable, Hashable {
    public var sipEnabled: Bool?
    public var gatekeeperEnabled: Bool?
    public var fileVaultEnabled: Bool?
    public var activationLockEnabled: Bool?
    public var activationLockRaw: String?
    public var mdmEnrolled: Bool?
    public var depEnrolled: Bool?
    public var cloudConfigRecordPresent: Bool?
    public var configurationProfileCount: Int?
    public var profileNames: [String]
    public var remoteManagementEnabled: Bool?
    public var remoteLoginEnabled: Bool?
    public var screenSharingEnabled: Bool?
    /// "Full Security", "Reduced Security", "Permissive Security" or Intel T2 equivalents.
    public var secureBootPolicy: String?
    public var hasSecureEnclaveChip: Bool?

    public init(
        sipEnabled: Bool? = nil, gatekeeperEnabled: Bool? = nil, fileVaultEnabled: Bool? = nil,
        activationLockEnabled: Bool? = nil, activationLockRaw: String? = nil, mdmEnrolled: Bool? = nil,
        depEnrolled: Bool? = nil, cloudConfigRecordPresent: Bool? = nil, configurationProfileCount: Int? = nil,
        profileNames: [String] = [], remoteManagementEnabled: Bool? = nil, remoteLoginEnabled: Bool? = nil,
        screenSharingEnabled: Bool? = nil, secureBootPolicy: String? = nil, hasSecureEnclaveChip: Bool? = nil
    ) {
        self.sipEnabled = sipEnabled; self.gatekeeperEnabled = gatekeeperEnabled; self.fileVaultEnabled = fileVaultEnabled
        self.activationLockEnabled = activationLockEnabled; self.activationLockRaw = activationLockRaw
        self.mdmEnrolled = mdmEnrolled; self.depEnrolled = depEnrolled; self.cloudConfigRecordPresent = cloudConfigRecordPresent
        self.configurationProfileCount = configurationProfileCount; self.profileNames = profileNames
        self.remoteManagementEnabled = remoteManagementEnabled; self.remoteLoginEnabled = remoteLoginEnabled
        self.screenSharingEnabled = screenSharingEnabled; self.secureBootPolicy = secureBootPolicy
        self.hasSecureEnclaveChip = hasSecureEnclaveChip
    }
}

public struct AudioVideoInfo: Codable, Sendable, Hashable {
    public var outputDevices: [String]
    public var inputDevices: [String]
    public var builtInSpeakersPresent: Bool?
    public var builtInMicrophonePresent: Bool?
    public var cameras: [String]

    public init(
        outputDevices: [String] = [], inputDevices: [String] = [], builtInSpeakersPresent: Bool? = nil,
        builtInMicrophonePresent: Bool? = nil, cameras: [String] = []
    ) {
        self.outputDevices = outputDevices; self.inputDevices = inputDevices
        self.builtInSpeakersPresent = builtInSpeakersPresent; self.builtInMicrophonePresent = builtInMicrophonePresent
        self.cameras = cameras
    }
}

public struct SystemSnapshot: Codable, Sendable, Hashable {
    public var hardware: HardwareInfo
    public var battery: BatteryInfo
    public var storage: StorageInfo
    public var displays: [DisplayInfo]
    public var wifi: WiFiInfo
    public var bluetooth: BluetoothInfo
    public var ports: PortsInfo
    public var thermal: ThermalInfo
    public var security: SecurityInfo
    public var audioVideo: AudioVideoInfo
    public var collectedAt: Date
    public var isSimulated: Bool
    /// Non-fatal problems encountered while probing (shown as diagnostics, never hidden).
    public var collectionErrors: [String]

    public init(
        hardware: HardwareInfo = .init(), battery: BatteryInfo = .init(), storage: StorageInfo = .init(),
        displays: [DisplayInfo] = [], wifi: WiFiInfo = .init(), bluetooth: BluetoothInfo = .init(),
        ports: PortsInfo = .init(), thermal: ThermalInfo = .init(), security: SecurityInfo = .init(),
        audioVideo: AudioVideoInfo = .init(), collectedAt: Date = Date(), isSimulated: Bool = false,
        collectionErrors: [String] = []
    ) {
        self.hardware = hardware; self.battery = battery; self.storage = storage; self.displays = displays
        self.wifi = wifi; self.bluetooth = bluetooth; self.ports = ports; self.thermal = thermal
        self.security = security; self.audioVideo = audioVideo; self.collectedAt = collectedAt
        self.isSimulated = isSimulated; self.collectionErrors = collectionErrors
    }
}

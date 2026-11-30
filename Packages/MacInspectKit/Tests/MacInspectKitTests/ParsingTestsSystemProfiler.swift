import XCTest
@testable import MacInspectKit

final class ParsingTestsSystemProfiler: XCTestCase {
    private let appleSilicon = "probe_sp_apple_silicon"
    private let intel = "probe_sp_intel"
    private let sataLegacy = "probe_sp_sata_legacy"

    // MARK: Hardware

    func testHardwareAppleSilicon() throws {
        let hardware = try XCTUnwrap(SPHardwareParser.parse(ProbeFixture.document(appleSilicon)))
        XCTAssertEqual(hardware.modelIdentifier, "MacBookPro18,3")
        XCTAssertEqual(hardware.modelName, "MacBook Pro")
        XCTAssertEqual(hardware.modelNumber, "MKGP3LL/A")
        XCTAssertEqual(hardware.chipType, "Apple M1 Pro")
        XCTAssertNil(hardware.cpuType)
        XCTAssertEqual(hardware.totalCores, 10)
        XCTAssertEqual(hardware.performanceCores, 8)
        XCTAssertEqual(hardware.efficiencyCores, 2)
        XCTAssertEqual(hardware.memoryBytes, 16 * 1_073_741_824)
        XCTAssertEqual(hardware.serialNumber, "TESTSERIAL01")
        XCTAssertEqual(hardware.firmwareVersion, "10151.101.3")
        XCTAssertEqual(hardware.activationLockRaw, "activation_lock_disabled")
        XCTAssertEqual(hardware.activationLockEnabled, false)
    }

    func testHardwareIntel() throws {
        let hardware = try XCTUnwrap(SPHardwareParser.parse(ProbeFixture.document(intel)))
        XCTAssertEqual(hardware.modelIdentifier, "MacBookPro16,1")
        XCTAssertNil(hardware.chipType)
        XCTAssertEqual(hardware.cpuType, "8-Core Intel Core i9")
        XCTAssertEqual(hardware.totalCores, 8)
        XCTAssertNil(hardware.performanceCores)
        XCTAssertNil(hardware.efficiencyCores)
        XCTAssertEqual(hardware.memoryBytes, 32 * 1_073_741_824)
        XCTAssertEqual(hardware.activationLockEnabled, true)
        XCTAssertEqual(hardware.firmwareVersion, "1916.80.2.0.0 (iBridge: 20.16.4252.0.0,0)")
    }

    func testHardwareLegacyActivationLockMissing() throws {
        let hardware = try XCTUnwrap(SPHardwareParser.parse(ProbeFixture.document(sataLegacy)))
        XCTAssertEqual(hardware.totalCores, 2)
        XCTAssertNil(hardware.activationLockRaw)
        XCTAssertNil(hardware.activationLockEnabled)
    }

    func testMemoryType() throws {
        XCTAssertEqual(SPMemoryParser.parse(try ProbeFixture.document(appleSilicon)), "LPDDR5")
        XCTAssertEqual(SPMemoryParser.parse(try ProbeFixture.document(intel)), "DDR4")
        XCTAssertNil(SPMemoryParser.parse(try ProbeFixture.document(sataLegacy)))
    }

    // MARK: Power

    func testPowerAppleSilicon() throws {
        let power = try XCTUnwrap(SPPowerParser.parse(ProbeFixture.document(appleSilicon)))
        XCTAssertEqual(power.batteryPresent, true)
        XCTAssertEqual(power.cycleCount, 212)
        XCTAssertEqual(power.condition, "Good")
        XCTAssertEqual(power.maximumCapacityPercent, 91)
        XCTAssertEqual(power.stateOfChargePercent, 81)
        XCTAssertEqual(power.isCharging, true)
        XCTAssertEqual(power.fullyCharged, false)
        XCTAssertEqual(power.chargerConnected, true)
        XCTAssertEqual(power.chargerWatts, 96)
        XCTAssertEqual(power.chargerName, "96W USB-C Power Adapter")
    }

    func testPowerIntel() throws {
        let power = try XCTUnwrap(SPPowerParser.parse(ProbeFixture.document(intel)))
        XCTAssertEqual(power.cycleCount, 1043)
        XCTAssertEqual(power.condition, "Service Recommended")
        XCTAssertNil(power.maximumCapacityPercent)
        XCTAssertEqual(power.fullyCharged, true)
        XCTAssertEqual(power.isCharging, false)
        XCTAssertEqual(power.chargerWatts, 60)
        XCTAssertNil(power.chargerName)
    }

    func testPowerWithoutBattery() throws {
        let power = try XCTUnwrap(SPPowerParser.parse(ProbeFixture.document(sataLegacy)))
        XCTAssertEqual(power.batteryPresent, false)
        XCTAssertNil(power.cycleCount)
        XCTAssertEqual(power.chargerConnected, true)
    }

    // MARK: Storage

    func testStorageNVMe() throws {
        let devices = SPStorageParser.parse(try ProbeFixture.document(appleSilicon))
        XCTAssertEqual(devices.count, 1)
        let drive = try XCTUnwrap(devices.first)
        XCTAssertEqual(drive.name, "APPLE SSD AP0512R")
        XCTAssertEqual(drive.model, "APPLE SSD AP0512R")
        XCTAssertEqual(drive.capacityBytes, 500_277_790_720)
        XCTAssertEqual(drive.smartStatus, "Verified")
        XCTAssertEqual(drive.isInternal, true)
        XCTAssertEqual(drive.isSolidState, true)
        XCTAssertEqual(drive.protocolName, "NVMe")
        XCTAssertEqual(drive.trimSupported, true)
        XCTAssertEqual(drive.bsdName, "disk0")
        XCTAssertNil(drive.smart)
    }

    func testStorageSATA() throws {
        let devices = SPStorageParser.parse(try ProbeFixture.document(sataLegacy))
        XCTAssertEqual(devices.count, 2)
        let internalDrive = devices[0]
        XCTAssertEqual(internalDrive.protocolName, "SATA")
        XCTAssertEqual(internalDrive.capacityBytes, 121_330_000_000)
        XCTAssertEqual(internalDrive.smartStatus, "Failing")
        XCTAssertEqual(internalDrive.isSolidState, true)
        XCTAssertEqual(internalDrive.isInternal, true)
        let external = devices[1]
        XCTAssertEqual(external.capacityBytes, 1_000_204_886_016)
        XCTAssertEqual(external.isInternal, false)
        XCTAssertEqual(external.isSolidState, false)
        XCTAssertEqual(external.trimSupported, false)
    }

    // MARK: Displays

    func testDisplaysAppleSilicon() throws {
        let summary = try XCTUnwrap(SPDisplaysParser.parse(ProbeFixture.document(appleSilicon)))
        XCTAssertEqual(summary.gpus, [SPGPUSummary(name: "Apple M1 Pro", coreCount: 16, vendor: "Apple", isIntegrated: true)])
        XCTAssertEqual(summary.displays.count, 2)

        let builtIn = summary.displays[0]
        XCTAssertEqual(builtIn.name, "Color LCD")
        XCTAssertTrue(builtIn.isBuiltIn)
        XCTAssertEqual(builtIn.pixelWidth, 3024)
        XCTAssertEqual(builtIn.pixelHeight, 1964)
        XCTAssertEqual(builtIn.refreshRateHz, 120)
        XCTAssertEqual(builtIn.displayType, "Built In Liquid Retina XDR")
        XCTAssertNil(builtIn.supportsEDR)

        let external = summary.displays[1]
        XCTAssertFalse(external.isBuiltIn)
        XCTAssertEqual(external.pixelWidth, 3840)
        XCTAssertEqual(external.refreshRateHz, 60)
        XCTAssertNil(external.displayType)
    }

    func testDisplaysIntelDeduplicatesPanelAcrossGPUs() throws {
        let summary = try XCTUnwrap(SPDisplaysParser.parse(ProbeFixture.document(intel)))
        XCTAssertEqual(summary.gpus.map(\.name), ["Intel UHD Graphics 630", "AMD Radeon Pro 5500M"])
        XCTAssertEqual(summary.gpus.map(\.isIntegrated), [true, false])
        XCTAssertNil(summary.gpus[1].coreCount)
        XCTAssertEqual(summary.displays.count, 1)
        XCTAssertEqual(summary.displays.first?.displayType, "Built In Retina LCD")
        XCTAssertEqual(summary.displays.first?.pixelWidth, 3072)
    }

    func testDisplayMergerFillsRefreshAndEDR() {
        let profiler = [
            DisplayInfo(name: "Color LCD", isBuiltIn: true, pixelWidth: 3024, pixelHeight: 1964, refreshRateHz: 60)
        ]
        let screens = [
            ScreenFacts(name: "Built-in Liquid Retina XDR Display", isBuiltIn: true, maximumRefreshRateHz: 120, supportsEDR: true),
            ScreenFacts(name: "Sidecar Display", isBuiltIn: false, pixelWidth: 2388, pixelHeight: 1668, maximumRefreshRateHz: 60, supportsEDR: false)
        ]
        let merged = DisplayMerger.merge(profiler: profiler, screens: screens)
        XCTAssertEqual(merged.count, 2)
        XCTAssertEqual(merged[0].name, "Color LCD")
        XCTAssertEqual(merged[0].refreshRateHz, 120)
        XCTAssertEqual(merged[0].supportsEDR, true)
        XCTAssertEqual(merged[0].pixelWidth, 3024)
        XCTAssertEqual(merged[1].name, "Sidecar Display")
        XCTAssertFalse(merged[1].isBuiltIn)
    }

    // MARK: Wireless

    func testAirPort() throws {
        let wifi = try XCTUnwrap(SPAirPortParser.parse(ProbeFixture.document(appleSilicon)))
        XCTAssertEqual(wifi.interfaceName, "en0")
        XCTAssertEqual(wifi.cardType, "Wi-Fi  (0x14E4, 0x4387)")
        XCTAssertEqual(wifi.supportedPHYModes, "802.11 a/b/g/n/ac/ax")
        XCTAssertEqual(wifi.isAssociated, true)
        XCTAssertEqual(wifi.isPoweredOn, true)

        let intelWiFi = try XCTUnwrap(SPAirPortParser.parse(ProbeFixture.document(intel)))
        XCTAssertEqual(intelWiFi.isPoweredOn, false)
        XCTAssertEqual(intelWiFi.isAssociated, false)

        XCTAssertNil(SPAirPortParser.parse(try ProbeFixture.document(sataLegacy)))
    }

    func testBluetoothModernLayout() throws {
        let bluetooth = try XCTUnwrap(SPBluetoothParser.parse(ProbeFixture.document(appleSilicon)))
        XCTAssertTrue(bluetooth.hardwarePresent)
        XCTAssertEqual(bluetooth.isPoweredOn, true)
        XCTAssertEqual(bluetooth.chipset, "BCM_4387")
        XCTAssertEqual(bluetooth.firmwareVersion, "22.1.534.2950")
        XCTAssertEqual(bluetooth.connectedDeviceCount, 1)
        XCTAssertEqual(bluetooth.pairedDeviceCount, 3)
    }

    func testBluetoothLegacyLayout() throws {
        let bluetooth = try XCTUnwrap(SPBluetoothParser.parse(ProbeFixture.document(intel)))
        XCTAssertEqual(bluetooth.isPoweredOn, true)
        XCTAssertEqual(bluetooth.chipset, "4364B0")
        XCTAssertEqual(bluetooth.connectedDeviceCount, 1)
        XCTAssertEqual(bluetooth.pairedDeviceCount, 2)
    }

    // MARK: Ports

    func testPortsAppleSilicon() throws {
        let ports = SPPortsParser.parse(try ProbeFixture.document(appleSilicon))
        XCTAssertEqual(ports.thunderboltBusCount, 3)
        XCTAssertEqual(ports.devices, [
            ConnectedDevice(name: "TS3 Plus", bus: "Thunderbolt", detail: "CalDigit, Inc."),
            ConnectedDevice(name: "USB Receiver", bus: "USB", detail: "Logitech")
        ])
    }

    func testPortsIntelSkipsBuiltInUSB() throws {
        let ports = SPPortsParser.parse(try ProbeFixture.document(intel))
        XCTAssertEqual(ports.thunderboltBusCount, 2)
        XCTAssertEqual(ports.devices.map(\.name), ["USB3.0 Hub", "Flash Drive"])
        XCTAssertFalse(ports.devices.contains { $0.name.contains("Internal") })
    }

    func testCardReader() throws {
        XCTAssertEqual(SPCardReaderParser.parse(try ProbeFixture.document(appleSilicon)), true)
        XCTAssertEqual(SPCardReaderParser.parse(try ProbeFixture.document(intel)), false)
        XCTAssertNil(SPCardReaderParser.parse(try ProbeFixture.document(sataLegacy)))
    }

    // MARK: Security-related profiler data

    func testConfigurationProfiles() throws {
        let none = try XCTUnwrap(SPConfigurationProfileParser.parse(ProbeFixture.document(appleSilicon)))
        XCTAssertEqual(none.count, 0)
        XCTAssertTrue(none.names.isEmpty)

        let managed = try XCTUnwrap(SPConfigurationProfileParser.parse(ProbeFixture.document(intel)))
        XCTAssertEqual(managed.count, 2)
        XCTAssertEqual(managed.names, ["Acme Corp MDM Profile", "Wi-Fi Settings"])

        XCTAssertNil(SPConfigurationProfileParser.parse(try ProbeFixture.document(sataLegacy)))
    }

    func testIBridge() throws {
        let bridge = try XCTUnwrap(SPiBridgeParser.parse(ProbeFixture.document(intel)))
        XCTAssertEqual(bridge.modelName, "Apple T2 Security Chip")
        XCTAssertEqual(bridge.secureBootPolicy, "Full Security")
        XCTAssertTrue(bridge.hasT1OrT2)
        XCTAssertNil(SPiBridgeParser.parse(try ProbeFixture.document(appleSilicon)))
        XCTAssertEqual(SPiBridgeParser.normalizePolicy("Medium Security"), "Medium Security")
        XCTAssertEqual(SPiBridgeParser.normalizePolicy("No Security"), "No Security")
    }

    // MARK: Malformed input

    func testMalformedAndEmptyInputNeverCrash() {
        let inputs: [Data] = [
            Data(),
            ProbeFixture.json("not json"),
            ProbeFixture.json("[1, 2, 3]"),
            ProbeFixture.json("{}"),
            ProbeFixture.json("{\"SPHardwareDataType\": \"oops\", \"SPPowerDataType\": 7, \"SPDisplaysDataType\": [1, \"x\"]}"),
            ProbeFixture.json("{\"SPHardwareDataType\": [{\"number_processors\": \"proc garbage\", \"physical_memory\": \"lots\"}]}")
        ]
        for input in inputs {
            _ = SPHardwareParser.parse(input)
            _ = SPMemoryParser.parse(input)
            _ = SPPowerParser.parse(input)
            _ = SPDisplaysParser.parse(input)
            _ = SPAirPortParser.parse(input)
            _ = SPBluetoothParser.parse(input)
            _ = SPCardReaderParser.parse(input)
            _ = SPConfigurationProfileParser.parse(input)
            _ = SPiBridgeParser.parse(input)
            XCTAssertNotNil(SPStorageParser.parse(input))
            XCTAssertNotNil(SPPortsParser.parse(input))
        }
        XCTAssertNil(SPHardwareParser.parse(Data()))
        XCTAssertNil(SPPowerParser.parse(ProbeFixture.json("{}")))
        XCTAssertTrue(SPStorageParser.parse(ProbeFixture.json("not json")).isEmpty)
        XCTAssertNil(SPPortsParser.parse(ProbeFixture.json("{}")).thunderboltBusCount)

        let garbage = SPHardwareParser.parse(inputs[5])
        XCTAssertNotNil(garbage)
        XCTAssertNil(garbage?.totalCores)
        XCTAssertNil(garbage?.memoryBytes)

        let wrongShapes = SPDisplaysParser.parse(inputs[4])
        XCTAssertEqual(wrongShapes?.gpus.count, 0)
    }

    func testValueHelpers() {
        XCTAssertEqual(ProfilerValue.bool("attrib_on"), true)
        XCTAssertEqual(ProfilerValue.bool("spdisplays_no"), false)
        XCTAssertEqual(ProfilerValue.bool("TRUE"), true)
        XCTAssertNil(ProfilerValue.bool("maybe"))
        XCTAssertEqual(ProfilerValue.int("91%"), 91)
        XCTAssertEqual(ProfilerValue.int("1,024"), 1024)
        XCTAssertEqual(ProfilerValue.binaryBytes("8 GB"), 8 * 1_073_741_824)
        XCTAssertEqual(ProfilerValue.decimalBytes("1 TB"), 1_000_000_000_000)
        XCTAssertNil(ProfilerValue.binaryBytes("unknown"))
        XCTAssertEqual(ProfilerValue.firstDecimal(in: " 120.00Hz"), 120)
    }
}

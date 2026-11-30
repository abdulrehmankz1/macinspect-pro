import XCTest
@testable import MacInspectKit

enum EvalFixtures {
    static let m1AirHardware = HardwareInfo(
        modelIdentifier: "MacBookAir10,1", modelName: "MacBook Air", chipName: "Apple M1", isAppleSilicon: true,
        cpuPhysicalCores: 8, cpuLogicalCores: 8, performanceCores: 4, efficiencyCores: 4, gpuName: "Apple M1",
        gpuCoreCount: 8, memoryBytes: 8 * 1_073_741_824, serialNumber: "C02TEST12345", osVersion: "14.5", osBuild: "23F79"
    )

    static func healthySnapshot(isSimulated: Bool = false) -> SystemSnapshot {
        SystemSnapshot(
            hardware: m1AirHardware,
            battery: BatteryInfo(isPresent: true, cycleCount: 120, designCapacitymAh: 4380, maxCapacitymAh: 4200,
                                 reportedMaxCapacityPercent: 95, currentChargePercent: 70, condition: "Normal",
                                 isCharging: true, externalPowerConnected: true, fullyCharged: false, temperatureCelsius: 31),
            storage: StorageInfo(
                devices: [StorageDevice(name: "APPLE SSD AP0256Q", capacityBytes: 251_000_193_024, smartStatus: "Verified", isInternal: true)],
                bootVolume: VolumeInfo(name: "Macintosh HD", totalBytes: 245_000_000_000, availableBytes: 120_000_000_000)
            ),
            displays: [DisplayInfo(name: "Color LCD", isBuiltIn: true, pixelWidth: 2560, pixelHeight: 1600, refreshRateHz: 60)],
            wifi: WiFiInfo(hardwarePresent: true, interfaceName: "en0", isPoweredOn: true, isAssociated: true, rssi: -52),
            bluetooth: BluetoothInfo(hardwarePresent: true, isPoweredOn: true),
            ports: PortsInfo(thunderboltBusCount: 2),
            thermal: ThermalInfo(thermalState: .nominal, fanReadingSupported: true, fans: []),
            security: SecurityInfo(sipEnabled: true, gatekeeperEnabled: true, fileVaultEnabled: true, activationLockEnabled: false,
                                   mdmEnrolled: false, depEnrolled: false, cloudConfigRecordPresent: false,
                                   configurationProfileCount: 0, remoteManagementEnabled: false, remoteLoginEnabled: false,
                                   screenSharingEnabled: false, secureBootPolicy: "Full Security", hasSecureEnclaveChip: true),
            audioVideo: AudioVideoInfo(outputDevices: ["MacBook Air Speakers"], inputDevices: ["MacBook Air Microphone"],
                                       builtInSpeakersPresent: true, builtInMicrophonePresent: true, cameras: ["FaceTime HD Camera"]),
            isSimulated: isSimulated
        )
    }

    static var m1AirSpec: MacModelSpec { MacCatalog.spec(forModelIdentifier: "MacBookAir10,1")! }

    static func evaluate(_ snapshot: SystemSnapshot, spec: MacModelSpec? = EvalFixtures.m1AirSpec) -> [String: CheckResult] {
        Dictionary(DiagnosticEvaluator.evaluate(snapshot, spec: spec).map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
    }

    static func status(_ id: String, _ snapshot: SystemSnapshot, spec: MacModelSpec? = EvalFixtures.m1AirSpec) -> TestStatus? {
        evaluate(snapshot, spec: spec)[id]?.status
    }
}

final class DiagnosticEvaluatorTests: XCTestCase {
    typealias F = EvalFixtures

    func testHealthySnapshotProducesStableUniqueIDs() {
        let results = DiagnosticEvaluator.evaluate(F.healthySnapshot(), spec: F.m1AirSpec)
        XCTAssertEqual(results.count, Set(results.map(\.id)).count)
        let requiredIDs = ["hardware.identity", "hardware.cpuCores", "hardware.gpuCores", "hardware.memory", "hardware.specMatch",
                        "battery.health", "battery.cycles", "battery.condition", "battery.charging", "battery.temperature",
                        "battery.designCapacityMatch", "battery.age", "battery.cycleConsistency", "storage.smart",
                        "storage.capacity", "storage.nvmeHealth", "security.activationLock", "security.mdm", "security.dep",
                        "security.profiles", "security.sip", "security.gatekeeper", "security.fileVault",
                        "security.remoteManagement", "security.secureBoot", "thermal.state", "thermal.fans",
                        "connectivity.wifi", "connectivity.bluetooth", "connectivity.thunderbolt", "audio.devices", "camera.devices"]
        let ids = Set(results.map(\.id))
        for id in requiredIDs { XCTAssertTrue(ids.contains(id), "Missing \(id)") }
        XCTAssertTrue(results.allSatisfy { $0.source == .automatic && !$0.isSimulated })
    }

    func testHealthySnapshotStatuses() {
        let results = F.evaluate(F.healthySnapshot())
        for id in ["hardware.identity", "hardware.cpuCores", "hardware.gpuCores", "hardware.specMatch", "hardware.memory",
                   "battery.health", "battery.cycles", "battery.condition", "battery.charging", "storage.smart", "storage.capacity",
                   "security.activationLock", "security.mdm", "security.dep", "security.sip", "connectivity.wifi", "camera.devices"] {
            XCTAssertEqual(results[id]?.status, .pass, id)
        }
        XCTAssertEqual(results["storage.nvmeHealth"]?.status, .notSupported)
        XCTAssertEqual(results["thermal.fans"]?.status, .notSupported, "Fanless M1 Air")
    }

    func testSimulatedFlagPropagates() {
        XCTAssertTrue(DiagnosticEvaluator.evaluate(F.healthySnapshot(isSimulated: true), spec: F.m1AirSpec).allSatisfy(\.isSimulated))
    }

    func testSerialEvidenceIsSensitive() throws {
        let identity = try XCTUnwrap(F.evaluate(F.healthySnapshot())["hardware.identity"])
        let serial = try XCTUnwrap(identity.evidence.first { $0.label == "Serial number" })
        XCTAssertTrue(serial.isSensitive)
        XCTAssertFalse(identity.evidence.contains { $0.value == "C02TEST12345" && !$0.isSensitive })
    }

    // MARK: Hardware

    func testCoreMismatchFails() {
        var snapshot = F.healthySnapshot()
        snapshot.hardware.gpuCoreCount = 10
        let results = F.evaluate(snapshot)
        XCTAssertEqual(results["hardware.specMatch"]?.status, .fail)
        XCTAssertEqual(results["hardware.gpuCores"]?.status, .fail)
        XCTAssertTrue(results["hardware.specMatch"]?.summary.contains("logic board swap") ?? false)

        snapshot = F.healthySnapshot()
        snapshot.hardware.performanceCores = 6
        snapshot.hardware.efficiencyCores = 2
        XCTAssertEqual(F.status("hardware.cpuCores", snapshot), .fail)
    }

    func testSevenCoreGPUIsValidOnM1Air() {
        var snapshot = F.healthySnapshot()
        snapshot.hardware.gpuCoreCount = 7
        XCTAssertEqual(F.status("hardware.specMatch", snapshot), .pass)
    }

    func testUnknownModelWarns() {
        var snapshot = F.healthySnapshot()
        snapshot.hardware.modelIdentifier = "Mac99,1"
        let results = F.evaluate(snapshot, spec: nil)
        XCTAssertEqual(results["hardware.identity"]?.status, .warning)
        XCTAssertEqual(results["hardware.specMatch"]?.status, .warning)
        XCTAssertEqual(results["hardware.memory"]?.status, .warning)
    }

    func testMissingCountsAreUnknown() {
        var snapshot = F.healthySnapshot()
        snapshot.hardware = HardwareInfo(modelIdentifier: "MacBookAir10,1", isAppleSilicon: true)
        let results = F.evaluate(snapshot)
        XCTAssertEqual(results["hardware.specMatch"]?.status, .unknown)
        XCTAssertEqual(results["hardware.cpuCores"]?.status, .unknown)
        XCTAssertEqual(results["hardware.gpuCores"]?.status, .unknown)
        XCTAssertEqual(results["hardware.memory"]?.status, .unknown)
    }

    func testNonFactoryMemoryWarns() {
        var snapshot = F.healthySnapshot()
        snapshot.hardware.memoryBytes = 12 * 1_073_741_824
        XCTAssertEqual(F.status("hardware.memory", snapshot), .warning)
    }

    func testIntelCoreVerification() throws {
        let spec = try XCTUnwrap(MacCatalog.spec(forModelIdentifier: "MacBookPro16,1"))
        var snapshot = F.healthySnapshot()
        snapshot.hardware = HardwareInfo(modelIdentifier: "MacBookPro16,1", cpuPhysicalCores: 8, memoryBytes: 16 * 1_073_741_824)
        XCTAssertEqual(F.status("hardware.specMatch", snapshot, spec: spec), .pass)
        XCTAssertEqual(F.status("hardware.gpuCores", snapshot, spec: spec), .notSupported)
        snapshot.hardware.cpuPhysicalCores = 4
        XCTAssertEqual(F.status("hardware.specMatch", snapshot, spec: spec), .fail)
    }

    // MARK: Battery

    private func batteryStatus(health: Int? = 95, cycles: Int? = 100, condition: String? = "Normal") -> (TestStatus?, TestStatus?, TestStatus?) {
        var snapshot = F.healthySnapshot()
        snapshot.battery.reportedMaxCapacityPercent = health
        snapshot.battery.cycleCount = cycles
        snapshot.battery.condition = condition
        let results = F.evaluate(snapshot)
        return (results["battery.health"]?.status, results["battery.cycles"]?.status, results["battery.condition"]?.status)
    }

    func testBatteryHealthBoundaries() {
        XCTAssertEqual(batteryStatus(health: 85).0, .pass)
        XCTAssertEqual(batteryStatus(health: 84).0, .warning)
        XCTAssertEqual(batteryStatus(health: 80).0, .warning)
        XCTAssertEqual(batteryStatus(health: 79).0, .fail)
    }

    func testBatteryHealthFromCapacityWhenPercentMissing() {
        var snapshot = F.healthySnapshot()
        snapshot.battery.reportedMaxCapacityPercent = nil
        snapshot.battery.designCapacitymAh = 5000
        snapshot.battery.maxCapacitymAh = 3950
        XCTAssertEqual(F.status("battery.health", snapshot), .fail)
        snapshot.battery.maxCapacitymAh = nil
        XCTAssertEqual(F.status("battery.health", snapshot), .unknown)
    }

    func testCycleBoundaries() {
        XCTAssertEqual(batteryStatus(cycles: 799).1, .pass)
        XCTAssertEqual(batteryStatus(cycles: 800).1, .warning)
        XCTAssertEqual(batteryStatus(cycles: 999).1, .warning)
        XCTAssertEqual(batteryStatus(cycles: 1000).1, .fail)
        XCTAssertEqual(batteryStatus(cycles: nil).1, .unknown)
    }

    func testBatteryCondition() {
        XCTAssertEqual(batteryStatus(condition: "Service Recommended").2, .fail)
        XCTAssertEqual(batteryStatus(condition: "Replace Soon").2, .fail)
        XCTAssertEqual(batteryStatus(condition: "Check Battery").2, .fail)
        XCTAssertEqual(batteryStatus(condition: "Normal").2, .pass)
        XCTAssertEqual(batteryStatus(condition: nil).2, .unknown)
    }

    func testMissingBatteryOnMacBookFails() {
        var snapshot = F.healthySnapshot()
        snapshot.battery = BatteryInfo(isPresent: false)
        let results = F.evaluate(snapshot)
        XCTAssertEqual(results["battery.health"]?.status, .fail)
        XCTAssertEqual(results["battery.cycles"]?.status, .unknown)
    }

    func testBatteryTemperatureBoundary() {
        var snapshot = F.healthySnapshot()
        snapshot.battery.temperatureCelsius = 45
        XCTAssertEqual(F.status("battery.temperature", snapshot), .pass)
        snapshot.battery.temperatureCelsius = 45.5
        XCTAssertEqual(F.status("battery.temperature", snapshot), .warning)
    }

    func testChargingStates() throws {
        var snapshot = F.healthySnapshot()
        snapshot.battery.isCharging = false
        snapshot.battery.fullyCharged = false
        let result = try XCTUnwrap(F.evaluate(snapshot)["battery.charging"])
        XCTAssertEqual(result.status, .warning)
        XCTAssertTrue(result.limitations.joined().contains("Optimized"))
        snapshot.battery.fullyCharged = true
        XCTAssertEqual(F.status("battery.charging", snapshot), .pass)
        snapshot.battery.externalPowerConnected = false
        XCTAssertEqual(F.status("battery.charging", snapshot), .notTested)
    }

    // MARK: Battery originality

    private func utc(_ year: Int, _ month: Int, _ day: Int) -> Date {
        BatteryRegistryParser.utcCalendar.date(from: DateComponents(year: year, month: month, day: day))!
    }

    /// M1 Air spec with a round reference capacity and a 2020 release year.
    private func originalitySpec(reference: Int? = 5000, appleSilicon: Bool = true) -> MacModelSpec {
        var spec = F.m1AirSpec
        spec.batteryDesignCapacitymAh = reference
        spec.year = 2020
        spec.isAppleSilicon = appleSilicon
        return spec
    }

    private func originalitySnapshot(design: Int? = 5000, cycles: Int? = 300, made: Date? = nil, collectedAt: Date? = nil) -> SystemSnapshot {
        var snapshot = F.healthySnapshot()
        snapshot.battery.designCapacitymAh = design
        snapshot.battery.cycleCount = cycles
        snapshot.battery.manufactureDate = made
        snapshot.collectedAt = collectedAt ?? utc(2026, 6, 1)
        return snapshot
    }

    func testCatalogReferenceMatchesHealthyM1Air() {
        let results = F.evaluate(F.healthySnapshot())
        XCTAssertEqual(results["battery.designCapacityMatch"]?.status, .pass)
        XCTAssertEqual(results["battery.cycleConsistency"]?.status, .pass)
        XCTAssertEqual(results["battery.age"]?.status, .notSupported, "Apple silicon dates are not read")
        XCTAssertFalse(results["battery.designCapacityMatch"]?.isCritical ?? true)
    }

    func testDesignCapacityMatchBoundaries() throws {
        let spec = originalitySpec()
        XCTAssertEqual(F.status("battery.designCapacityMatch", originalitySnapshot(design: 5400), spec: spec), .pass)
        XCTAssertEqual(F.status("battery.designCapacityMatch", originalitySnapshot(design: 4600), spec: spec), .pass)
        XCTAssertEqual(F.status("battery.designCapacityMatch", originalitySnapshot(design: 4599), spec: spec), .warning)
        let over = try XCTUnwrap(F.evaluate(originalitySnapshot(design: 5401), spec: spec)["battery.designCapacityMatch"])
        XCTAssertEqual(over.status, .warning)
        XCTAssertTrue(over.summary.contains("8.0%"))
        XCTAssertTrue(over.summary.contains("non-Apple part"))
        XCTAssertFalse(over.isCritical)
        XCTAssertTrue(over.limitations.joined().contains("can't prove a battery is genuine"))
    }

    func testDesignCapacityMatchMissingValues() {
        XCTAssertEqual(F.status("battery.designCapacityMatch", originalitySnapshot(), spec: originalitySpec(reference: nil)), .notSupported)
        XCTAssertEqual(F.status("battery.designCapacityMatch", originalitySnapshot(), spec: nil), .notSupported)
        XCTAssertEqual(F.status("battery.designCapacityMatch", originalitySnapshot(design: nil), spec: originalitySpec()), .unknown)
    }

    func testBatteryAgeTwelveMonthThreshold() throws {
        let spec = originalitySpec()
        XCTAssertEqual(F.status("battery.age", originalitySnapshot(made: utc(2019, 9, 1)), spec: spec), .pass)
        XCTAssertEqual(F.status("battery.age", originalitySnapshot(made: utc(2021, 12, 31)), spec: spec), .pass)
        let replaced = try XCTUnwrap(F.evaluate(originalitySnapshot(made: utc(2022, 1, 1)), spec: spec)["battery.age"])
        XCTAssertEqual(replaced.status, .warning)
        XCTAssertTrue(replaced.summary.contains("Jan 2022"))
        XCTAssertTrue(replaced.summary.contains("Replacement isn't a defect"))
        XCTAssertFalse(replaced.isCritical)
    }

    func testBatteryAgeUnreadableVersusUnsupported() {
        XCTAssertEqual(F.status("battery.age", originalitySnapshot(), spec: originalitySpec(appleSilicon: true)), .notSupported)
        XCTAssertEqual(F.status("battery.age", originalitySnapshot(), spec: originalitySpec(appleSilicon: false)), .unknown)
        XCTAssertEqual(F.status("battery.age", originalitySnapshot(made: utc(2027, 1, 1)), spec: originalitySpec()), .unknown, "Future date")
        XCTAssertEqual(F.status("battery.age", originalitySnapshot(made: utc(2017, 6, 1)), spec: originalitySpec()), .unknown, "Before the model existed")
        XCTAssertEqual(F.status("battery.age", originalitySnapshot(made: utc(2020, 6, 1)), spec: nil), .notSupported)
    }

    func testCycleConsistencyBoundaries() throws {
        let spec = originalitySpec()
        let threeYears = utc(2023, 1, 1)
        XCTAssertEqual(F.status("battery.cycleConsistency", originalitySnapshot(cycles: 49, collectedAt: threeYears), spec: spec), .warning)
        XCTAssertEqual(F.status("battery.cycleConsistency", originalitySnapshot(cycles: 50, collectedAt: threeYears), spec: spec), .pass)
        XCTAssertEqual(F.status("battery.cycleConsistency", originalitySnapshot(cycles: 5, collectedAt: utc(2022, 12, 31)), spec: spec), .pass)
        XCTAssertEqual(F.status("battery.cycleConsistency", originalitySnapshot(cycles: nil), spec: spec), .unknown)

        let replaced = try XCTUnwrap(F.evaluate(originalitySnapshot(cycles: 12, made: utc(2022, 3, 1), collectedAt: threeYears),
                                                spec: spec)["battery.cycleConsistency"])
        XCTAssertEqual(replaced.status, .pass)
        XCTAssertTrue(replaced.summary.contains("replaced"))
        let original = try XCTUnwrap(F.evaluate(originalitySnapshot(cycles: 12, made: utc(2020, 3, 1), collectedAt: threeYears),
                                                spec: spec)["battery.cycleConsistency"])
        XCTAssertEqual(original.status, .warning)
        XCTAssertFalse(original.isCritical)
    }

    func testMissingBatteryMarksOriginalityChecksUnreadable() {
        var snapshot = F.healthySnapshot()
        snapshot.battery = BatteryInfo(isPresent: false)
        let results = F.evaluate(snapshot)
        for id in ["battery.designCapacityMatch", "battery.age", "battery.cycleConsistency"] {
            XCTAssertEqual(results[id]?.status, .unknown, id)
        }
    }

    // MARK: Storage

    private func storageSnapshot(smartStatus: String? = "Verified", smart: SMARTDetails? = nil) -> SystemSnapshot {
        var snapshot = F.healthySnapshot()
        snapshot.storage.devices[0].smartStatus = smartStatus
        snapshot.storage.devices[0].smart = smart
        return snapshot
    }

    func testSmartStatus() throws {
        XCTAssertEqual(F.status("storage.smart", storageSnapshot(smartStatus: "Verified")), .pass)
        let failing = try XCTUnwrap(F.evaluate(storageSnapshot(smartStatus: "Failing"))["storage.smart"])
        XCTAssertEqual(failing.status, .fail)
        XCTAssertTrue(failing.isCritical)
        XCTAssertEqual(F.status("storage.smart", storageSnapshot(smartStatus: nil)), .unknown)
    }

    func testNVMeThresholds() throws {
        func status(_ details: SMARTDetails) -> TestStatus? { F.status("storage.nvmeHealth", storageSnapshot(smart: details)) }
        XCTAssertEqual(status(SMARTDetails(percentageUsed: 69, source: "smartctl")), .pass)
        XCTAssertEqual(status(SMARTDetails(percentageUsed: 70, source: "smartctl")), .warning)
        XCTAssertEqual(status(SMARTDetails(percentageUsed: 89, source: "smartctl")), .warning)
        XCTAssertEqual(status(SMARTDetails(percentageUsed: 90, source: "smartctl")), .fail)
        XCTAssertEqual(status(SMARTDetails(percentageUsed: 5, mediaErrors: 1, source: "smartctl")), .fail)
        XCTAssertEqual(status(SMARTDetails(percentageUsed: 5, mediaErrors: 0, criticalWarning: 0, source: "smartctl")), .pass)
        XCTAssertEqual(status(SMARTDetails(source: "smartctl")), .unknown)

        let spare = try XCTUnwrap(F.evaluate(storageSnapshot(smart: SMARTDetails(availableSparePercent: 5, availableSpareThresholdPercent: 10, source: "smartctl")))["storage.nvmeHealth"])
        XCTAssertEqual(spare.status, .fail)
        XCTAssertTrue(spare.isCritical)
        let warning = try XCTUnwrap(F.evaluate(storageSnapshot(smart: SMARTDetails(criticalWarning: 4, source: "smartctl")))["storage.nvmeHealth"])
        XCTAssertEqual(warning.status, .fail)
        XCTAssertTrue(warning.isCritical)
    }

    func testCapacityAndFreeSpace() {
        var snapshot = F.healthySnapshot()
        snapshot.storage.devices[0].capacityBytes = 121_000_000_000
        XCTAssertEqual(F.status("storage.capacity", snapshot), .warning, "128 GB is not an M1 Air option")
        snapshot.storage.devices[0].capacityBytes = 1_000_555_581_440
        XCTAssertEqual(F.status("storage.capacity", snapshot), .pass)
        snapshot.storage.bootVolume = VolumeInfo(name: "Macintosh HD", totalBytes: 1_000_000, availableBytes: 99_999)
        XCTAssertEqual(F.status("storage.freeSpace", snapshot), .warning)
        snapshot.storage.bootVolume = VolumeInfo(name: "Macintosh HD", totalBytes: 1_000_000, availableBytes: 100_000)
        XCTAssertEqual(F.status("storage.freeSpace", snapshot), .pass)
    }

    // MARK: Security

    private func security(_ change: (inout SecurityInfo) -> Void, spec: MacModelSpec? = EvalFixtures.m1AirSpec) -> [String: CheckResult] {
        var snapshot = F.healthySnapshot()
        change(&snapshot.security)
        return F.evaluate(snapshot, spec: spec)
    }

    func testActivationLock() throws {
        let on = try XCTUnwrap(security { $0.activationLockEnabled = true }["security.activationLock"])
        XCTAssertEqual(on.status, .fail)
        XCTAssertTrue(on.isCritical)
        XCTAssertTrue(on.recommendation?.contains("Find My") ?? false)

        let off = try XCTUnwrap(security { _ in }["security.activationLock"])
        XCTAssertEqual(off.status, .pass)
        XCTAssertTrue(off.isCritical)
        XCTAssertTrue(off.limitations.contains { $0.contains("Local indicator only") })

        let unknown = try XCTUnwrap(security { $0.activationLockEnabled = nil }["security.activationLock"])
        XCTAssertEqual(unknown.status, .unknown)
        XCTAssertTrue(unknown.isCritical)

        let preT2 = try XCTUnwrap(MacCatalog.spec(forModelIdentifier: "MacBookPro14,1"))
        let legacy = try XCTUnwrap(security({ $0.activationLockEnabled = nil }, spec: preT2)["security.activationLock"])
        XCTAssertEqual(legacy.status, .notSupported)
        XCTAssertFalse(legacy.isCritical)
        XCTAssertTrue(legacy.summary.contains("T2"))
    }

    func testManagementEnrollment() throws {
        let mdm = try XCTUnwrap(security { $0.mdmEnrolled = true }["security.mdm"])
        XCTAssertEqual(mdm.status, .fail)
        XCTAssertTrue(mdm.isCritical)
        let dep = try XCTUnwrap(security { $0.depEnrolled = true }["security.dep"])
        XCTAssertEqual(dep.status, .fail)
        XCTAssertTrue(dep.isCritical)
        let cloud = try XCTUnwrap(security { $0.cloudConfigRecordPresent = true }["security.dep"])
        XCTAssertEqual(cloud.status, .warning)
        XCTAssertTrue(cloud.isCritical)
        XCTAssertTrue(cloud.summary.contains("Apple Business Manager"))
        XCTAssertEqual(security { $0.mdmEnrolled = nil }["security.mdm"]?.status, .unknown)
    }

    func testSecuritySettings() {
        XCTAssertEqual(security { $0.configurationProfileCount = 2 }["security.profiles"]?.status, .warning)
        XCTAssertEqual(security { $0.sipEnabled = false }["security.sip"]?.status, .warning)
        XCTAssertEqual(security { $0.gatekeeperEnabled = false }["security.gatekeeper"]?.status, .warning)
        XCTAssertEqual(security { $0.fileVaultEnabled = false }["security.fileVault"]?.status, .pass)
        XCTAssertEqual(security { $0.fileVaultEnabled = true }["security.fileVault"]?.status, .pass)
        XCTAssertEqual(security { $0.remoteLoginEnabled = true }["security.remoteManagement"]?.status, .warning)
        XCTAssertEqual(security { $0.screenSharingEnabled = true }["security.remoteManagement"]?.status, .warning)
        XCTAssertEqual(security { $0.secureBootPolicy = "Reduced Security" }["security.secureBoot"]?.status, .warning)
        XCTAssertEqual(security { $0.secureBootPolicy = "Permissive Security" }["security.secureBoot"]?.status, .warning)
        XCTAssertEqual(security { $0.secureBootPolicy = nil }["security.secureBoot"]?.status, .unknown)
        XCTAssertEqual(security { $0.secureBootPolicy = "Full Security" }["security.secureBoot"]?.status, .pass)
    }

    func testEverySecurityPassDisclaimsPermanentRelease() {
        let passes = F.evaluate(F.healthySnapshot()).values.filter { $0.area == .security && $0.status == .pass }
        XCTAssertFalse(passes.isEmpty)
        for result in passes {
            XCTAssertTrue(result.limitations.contains(DiagnosticEvaluator.securityPassLimitation), result.id)
        }
    }

    // MARK: Thermal

    private func thermal(_ info: ThermalInfo, spec: MacModelSpec? = EvalFixtures.m1AirSpec) -> [String: CheckResult] {
        var snapshot = F.healthySnapshot()
        snapshot.thermal = info
        return F.evaluate(snapshot, spec: spec)
    }

    func testThermalStates() {
        XCTAssertEqual(thermal(ThermalInfo(thermalState: .nominal))["thermal.state"]?.status, .pass)
        XCTAssertEqual(thermal(ThermalInfo(thermalState: .fair))["thermal.state"]?.status, .pass)
        XCTAssertEqual(thermal(ThermalInfo(thermalState: .serious))["thermal.state"]?.status, .warning)
        XCTAssertEqual(thermal(ThermalInfo(thermalState: .critical))["thermal.state"]?.status, .fail)
        XCTAssertEqual(thermal(ThermalInfo(thermalState: .unknown))["thermal.state"]?.status, .unknown)
    }

    func testFans() throws {
        let pro = try XCTUnwrap(MacCatalog.spec(forModelIdentifier: "MacBookPro18,3"))
        XCTAssertEqual(thermal(ThermalInfo(fanReadingSupported: false), spec: pro)["thermal.fans"]?.status, .unknown)
        XCTAssertEqual(thermal(ThermalInfo(fanReadingSupported: true, fans: []))["thermal.fans"]?.status, .notSupported)
        XCTAssertEqual(thermal(ThermalInfo(fanReadingSupported: true, fans: []), spec: pro)["thermal.fans"]?.status, .fail)
        let partial = [FanReading(index: 0, currentRPM: 2000, minRPM: 1200, maxRPM: 5800), FanReading(index: 1, currentRPM: 0, minRPM: 1200, maxRPM: 5800)]
        XCTAssertEqual(thermal(ThermalInfo(fanReadingSupported: true, fans: partial), spec: pro)["thermal.fans"]?.status, .warning)
        let idle = [FanReading(index: 0, currentRPM: 0), FanReading(index: 1, currentRPM: 0)]
        let idleResult = try XCTUnwrap(thermal(ThermalInfo(thermalState: .nominal, fanReadingSupported: true, fans: idle), spec: pro)["thermal.fans"])
        XCTAssertEqual(idleResult.status, .warning)
        XCTAssertTrue(idleResult.summary.contains("re-check after a benchmark"))
        XCTAssertEqual(thermal(ThermalInfo(thermalState: .serious, fanReadingSupported: true, fans: idle), spec: pro)["thermal.fans"]?.status, .warning)
        let spinning = [FanReading(index: 0, currentRPM: 2000, minRPM: 1200, maxRPM: 5800), FanReading(index: 1, currentRPM: 2100, minRPM: 1200, maxRPM: 5800)]
        XCTAssertEqual(thermal(ThermalInfo(fanReadingSupported: true, fans: spinning), spec: pro)["thermal.fans"]?.status, .pass)
    }

    // MARK: Connectivity, audio, camera

    func testWiFi() {
        var snapshot = F.healthySnapshot()
        XCTAssertEqual(F.status("connectivity.wifi", snapshot), .pass)
        snapshot.wifi.rssi = -80
        XCTAssertEqual(F.status("connectivity.wifi", snapshot), .warning)
        snapshot.wifi.isAssociated = false
        XCTAssertEqual(F.status("connectivity.wifi", snapshot), .pass)
        snapshot.wifi.isPoweredOn = false
        XCTAssertEqual(F.status("connectivity.wifi", snapshot), .warning)
        snapshot.wifi = WiFiInfo(hardwarePresent: false)
        XCTAssertEqual(F.status("connectivity.wifi", snapshot), .fail)
        snapshot.collectionErrors = ["CoreWLAN unavailable"]
        XCTAssertEqual(F.status("connectivity.wifi", snapshot), .unknown)
    }

    func testBluetooth() {
        var snapshot = F.healthySnapshot()
        XCTAssertEqual(F.status("connectivity.bluetooth", snapshot), .pass)
        snapshot.bluetooth.isPoweredOn = false
        XCTAssertEqual(F.status("connectivity.bluetooth", snapshot), .warning)
        snapshot.bluetooth = BluetoothInfo(hardwarePresent: false)
        XCTAssertEqual(F.status("connectivity.bluetooth", snapshot), .fail)
    }

    func testAudioAndCamera() {
        var snapshot = F.healthySnapshot()
        snapshot.audioVideo.builtInMicrophonePresent = false
        snapshot.audioVideo.cameras = []
        let results = F.evaluate(snapshot)
        XCTAssertEqual(results["audio.devices"]?.status, .warning)
        XCTAssertEqual(results["camera.devices"]?.status, .warning)
        snapshot.audioVideo = AudioVideoInfo()
        XCTAssertEqual(F.status("audio.devices", snapshot), .unknown)
    }

    func testUnreadableVersusUnsupportedAreDistinct() throws {
        var noCapacity = F.healthySnapshot()
        noCapacity.battery.reportedMaxCapacityPercent = nil
        noCapacity.battery.maxCapacitymAh = nil
        let capacity = try XCTUnwrap(F.evaluate(noCapacity)["battery.health"])
        XCTAssertEqual(capacity.status, .unknown)
        XCTAssertTrue(capacity.summary.contains("could not be read"))

        let lockUnread = try XCTUnwrap(security { $0.activationLockEnabled = nil }["security.activationLock"])
        XCTAssertEqual(lockUnread.status, .unknown)
        XCTAssertTrue(lockUnread.isCritical)
        let preT2 = try XCTUnwrap(MacCatalog.spec(forModelIdentifier: "MacBookPro14,1"))
        XCTAssertEqual(security({ $0.activationLockEnabled = nil }, spec: preT2)["security.activationLock"]?.status, .notSupported)
        XCTAssertEqual(security({ $0.secureBootPolicy = nil }, spec: preT2)["security.secureBoot"]?.status, .notSupported)

        let pro = try XCTUnwrap(MacCatalog.spec(forModelIdentifier: "MacBookPro18,3"))
        XCTAssertEqual(thermal(ThermalInfo(fanReadingSupported: true, fans: []))["thermal.fans"]?.status, .notSupported)
        XCTAssertEqual(thermal(ThermalInfo(fanReadingSupported: false))["thermal.fans"]?.status, .notSupported)
        XCTAssertEqual(thermal(ThermalInfo(fanReadingSupported: false), spec: pro)["thermal.fans"]?.status, .unknown)
        XCTAssertEqual(thermal(ThermalInfo(thermalState: .unknown))["thermal.state"]?.status, .unknown)

        let mixed = [CheckResult(id: "a", area: .battery, title: "A", status: .pass, summary: ""),
                     CheckResult(id: "b", area: .battery, title: "B", status: .unknown, summary: "")]
        XCTAssertEqual(mixed.rolledUpStatus, .unknown)
    }
}

final class BenchmarkEvaluatorTests: XCTestCase {
    typealias F = EvalFixtures

    private func evaluate(_ results: [BenchmarkResult], hardware: HardwareInfo = EvalFixtures.m1AirHardware,
                          spec: MacModelSpec? = EvalFixtures.m1AirSpec) -> [String: CheckResult] {
        Dictionary(BenchmarkEvaluator.evaluate(results, hardware: hardware, spec: spec).map { ($0.id, $0) },
                   uniquingKeysWith: { first, _ in first })
    }

    func testMissingResultsAreNotTested() {
        let results = evaluate([])
        XCTAssertEqual(results.count, BenchmarkKind.allCases.count)
        for kind in BenchmarkKind.allCases {
            XCTAssertEqual(results["performance.\(kind.rawValue)"]?.status, .notTested)
        }
    }

    func testStableRunPasses() {
        let single = BenchmarkResult(kind: .cpuSingleCore, value: 1000, unit: "Mops/s", durationSeconds: 8, samples: [1000, 1010, 990, 1000, 1005, 995])
        let multi = BenchmarkResult(kind: .cpuMultiCore, value: 6000, unit: "Mops/s", durationSeconds: 8, samples: [6000, 6050, 5950, 6000, 6020, 5980])
        let results = evaluate([single, multi])
        XCTAssertEqual(results["performance.cpuSingleCore"]?.status, .pass)
        XCTAssertEqual(results["performance.cpuMultiCore"]?.status, .pass)
        XCTAssertEqual(results["performance.cpuSingleCore"]?.source, .benchmark)
    }

    func testPoorScalingWarns() {
        let single = BenchmarkResult(kind: .cpuSingleCore, value: 1000, unit: "Mops/s", durationSeconds: 8)
        let multi = BenchmarkResult(kind: .cpuMultiCore, value: 3100, unit: "Mops/s", durationSeconds: 8)
        XCTAssertEqual(evaluate([single, multi])["performance.cpuMultiCore"]?.status, .warning, "3.1× < 40% of 8 cores")
        let ok = BenchmarkResult(kind: .cpuMultiCore, value: 3300, unit: "Mops/s", durationSeconds: 8)
        XCTAssertEqual(evaluate([single, ok])["performance.cpuMultiCore"]?.status, .pass)
    }

    func testThrottlingDropWarnsAndMentionsFanless() throws {
        let samples: [Double] = [100, 100, 100, 90, 85, 80, 70, 70, 70]
        let result = BenchmarkResult(kind: .stability, value: 70, unit: "% sustained", durationSeconds: 30, samples: samples)
        let check = try XCTUnwrap(evaluate([result])["performance.stability"])
        XCTAssertEqual(check.status, .warning)
        XCTAssertTrue(check.summary.contains("thermal throttling"))
        XCTAssertTrue(check.limitations.contains { $0.contains("fanless") })
    }

    func testHighVariationWarns() {
        let result = BenchmarkResult(kind: .cpuSingleCore, value: 1000, unit: "Mops/s", durationSeconds: 8, samples: [1500, 500, 1500, 500, 1500, 500])
        XCTAssertEqual(evaluate([result])["performance.cpuSingleCore"]?.status, .warning)
    }

    func testThermalEndWarns() {
        let result = BenchmarkResult(kind: .cpuSingleCore, value: 1000, unit: "Mops/s", durationSeconds: 8, thermalEnd: .serious)
        XCTAssertEqual(evaluate([result])["performance.cpuSingleCore"]?.status, .warning)
    }

    func testMetalCorrectnessFailure() {
        let bad = BenchmarkResult(kind: .gpuMetal, value: 500, unit: "GFLOPS", durationSeconds: 5,
                                  notes: ["Correctness check: 12 mismatches in output buffer"])
        XCTAssertEqual(evaluate([bad])["performance.gpuMetal"]?.status, .fail)
        let good = BenchmarkResult(kind: .gpuMetal, value: 500, unit: "GFLOPS", durationSeconds: 5, notes: ["Correctness verified."])
        XCTAssertEqual(evaluate([good])["performance.gpuMetal"]?.status, .pass)
    }

    func testDiskBelowQuarterOfReferenceWarns() {
        let slow = BenchmarkResult(kind: .diskRead, value: 400, unit: "MB/s", durationSeconds: 5)
        XCTAssertEqual(evaluate([slow])["performance.diskRead"]?.status, .warning)
        let fine = BenchmarkResult(kind: .diskRead, value: 2.5, unit: "GB/s", durationSeconds: 5)
        XCTAssertEqual(evaluate([fine])["performance.diskRead"]?.status, .pass)
        let unknownUnit = BenchmarkResult(kind: .diskWrite, value: 1, unit: "blocks", durationSeconds: 5)
        XCTAssertEqual(evaluate([unknownUnit])["performance.diskWrite"]?.status, .pass)
    }

    func testInvalidValueIsNotAPass() {
        let zero = BenchmarkResult(kind: .memoryBandwidth, value: 0, unit: "GB/s", durationSeconds: 5)
        XCTAssertEqual(evaluate([zero])["performance.memoryBandwidth"]?.status, .warning)
    }

    func testSimulatedFlagFollowsResult() {
        let simulated = BenchmarkResult(kind: .diskWrite, value: 2000, unit: "MB/s", durationSeconds: 5, isSimulated: true)
        let results = evaluate([simulated])
        XCTAssertEqual(results["performance.diskWrite"]?.isSimulated, true)
        XCTAssertEqual(results["performance.diskRead"]?.isSimulated, true)
    }

    func testPerformanceTier() throws {
        XCTAssertEqual(BenchmarkEvaluator.PerformanceTier(hardware: HardwareInfo(chipName: "Apple M2 Max"), spec: nil), .appleMax)
        XCTAssertEqual(BenchmarkEvaluator.PerformanceTier(hardware: HardwareInfo(chipName: "Apple M3 Pro"), spec: nil), .applePro)
        let legacy = try XCTUnwrap(MacCatalog.spec(forModelIdentifier: "MacBookPro14,1"))
        XCTAssertEqual(BenchmarkEvaluator.PerformanceTier(hardware: HardwareInfo(), spec: legacy), .intelLegacy)
        XCTAssertEqual(BenchmarkEvaluator.PerformanceTier(hardware: HardwareInfo(), spec: nil), .unknown)
    }
}

import XCTest
@testable import MacInspectKit

final class CatalogTests: XCTestCase {
    static let expectedIdentifiers = [
        "MacBookPro14,1", "MacBookPro14,2", "MacBookPro14,3",
        "MacBookPro15,1", "MacBookPro15,2", "MacBookPro15,3", "MacBookPro15,4",
        "MacBookPro16,1", "MacBookPro16,2", "MacBookPro16,3", "MacBookPro16,4",
        "MacBookPro17,1", "MacBookPro18,1", "MacBookPro18,2", "MacBookPro18,3", "MacBookPro18,4",
        "Mac14,7", "Mac14,5", "Mac14,9", "Mac14,6", "Mac14,10",
        "Mac15,3", "Mac15,6", "Mac15,7", "Mac15,8", "Mac15,9", "Mac15,10", "Mac15,11",
        "MacBookAir7,2", "MacBookAir8,1", "MacBookAir8,2", "MacBookAir9,1", "MacBookAir10,1",
        "Mac14,2", "Mac14,15", "Mac15,12", "Mac15,13"
    ]

    func testEveryListedIdentifierResolves() {
        for id in Self.expectedIdentifiers {
            let spec = MacCatalog.spec(forModelIdentifier: id)
            XCTAssertNotNil(spec, "Missing \(id)")
            XCTAssertTrue(spec?.modelIdentifiers.contains(id) ?? false, "\(id) resolved to the wrong spec")
        }
    }

    func testNoDuplicateIdentifiers() {
        let identifiers = MacCatalog.all.flatMap(\.modelIdentifiers)
        XCTAssertEqual(identifiers.count, Set(identifiers).count)
        XCTAssertEqual(Set(identifiers.map { $0.lowercased() }).count, identifiers.count)
    }

    func testLookupIsTolerantOfCaseAndWhitespace() {
        XCTAssertEqual(MacCatalog.spec(forModelIdentifier: " macbookair10,1 ")?.marketingName, "MacBook Air (M1, 2020)")
        XCTAssertNil(MacCatalog.spec(forModelIdentifier: ""))
        XCTAssertNil(MacCatalog.spec(forModelIdentifier: "Macmini9,1"))
    }

    func testSpecsAreInternallyConsistent() {
        for spec in MacCatalog.all {
            XCTAssertFalse(spec.coreConfigurations.isEmpty, spec.marketingName)
            XCTAssertFalse(spec.memoryOptionsGB.isEmpty, spec.marketingName)
            XCTAssertFalse(spec.storageOptionsGB.isEmpty, spec.marketingName)
            XCTAssertTrue((2017...2024).contains(spec.year), spec.marketingName)
            XCTAssertTrue(spec.marketingName.hasPrefix("MacBook Air") || spec.marketingName.hasPrefix("MacBook Pro"))
            XCTAssertGreaterThan(spec.ports.thunderboltOrUSBC, 0, spec.marketingName)
            XCTAssertEqual(Set(spec.coreConfigurations).count, spec.coreConfigurations.count, "Duplicate config in \(spec.marketingName)")
            for config in spec.coreConfigurations where spec.isAppleSilicon {
                XCTAssertNotNil(config.gpuCores, spec.marketingName)
                XCTAssertEqual((config.performanceCores ?? 0) + (config.efficiencyCores ?? 0), config.cpuCores, spec.marketingName)
            }
            if spec.hasTouchBar { XCTAssertTrue(spec.hasTouchID, "Touch Bar models all have Touch ID: \(spec.marketingName)") }
        }
    }

    func testBatteryReferenceCapacities() {
        for spec in MacCatalog.all {
            if let capacity = spec.batteryDesignCapacitymAh {
                XCTAssertTrue((3000...10000).contains(capacity), spec.marketingName)
            } else {
                XCTAssertGreaterThan(spec.year, 2023, "Missing reference capacity: \(spec.marketingName)")
            }
        }
        XCTAssertEqual(MacCatalog.spec(forModelIdentifier: "MacBookPro18,3")?.batteryDesignCapacitymAh, 6249)
        XCTAssertEqual(MacCatalog.spec(forModelIdentifier: "MacBookAir10,1")?.batteryDesignCapacitymAh, 4382)
        XCTAssertEqual(MacCatalog.spec(forModelIdentifier: "MacBookPro17,1")?.batteryDesignCapacitymAh, 5103)
        XCTAssertEqual(MacCatalog.spec(forModelIdentifier: "MacBookPro18,2")?.batteryDesignCapacitymAh, 8693)
    }

    func testAppleSiliconAirsAreFanlessAndIntelAirsHaveFans() {
        for spec in MacCatalog.all where spec.marketingName.hasPrefix("MacBook Air") {
            XCTAssertEqual(spec.hasFans, !spec.isAppleSilicon, spec.marketingName)
        }
        for spec in MacCatalog.all where spec.marketingName.hasPrefix("MacBook Pro") {
            XCTAssertTrue(spec.hasFans, spec.marketingName)
        }
    }

    func testKnownCoreConfigurations() throws {
        let m1Air = try XCTUnwrap(MacCatalog.spec(forModelIdentifier: "MacBookAir10,1"))
        XCTAssertEqual(Set(m1Air.coreConfigurations.compactMap(\.gpuCores)), [7, 8])
        let m1Pro14 = try XCTUnwrap(MacCatalog.spec(forModelIdentifier: "MacBookPro18,3"))
        XCTAssertTrue(m1Pro14.coreConfigurations.contains(.init(cpuCores: 8, performanceCores: 6, efficiencyCores: 2, gpuCores: 14)))
        XCTAssertTrue(m1Pro14.coreConfigurations.contains(.init(cpuCores: 10, performanceCores: 8, efficiencyCores: 2, gpuCores: 32)))
        let m3Pro = try XCTUnwrap(MacCatalog.spec(forModelIdentifier: "Mac15,6"))
        XCTAssertTrue(m3Pro.coreConfigurations.contains(.init(cpuCores: 11, performanceCores: 5, efficiencyCores: 6, gpuCores: 14)))
        XCTAssertTrue(m3Pro.coreConfigurations.contains(.init(cpuCores: 16, performanceCores: 12, efficiencyCores: 4, gpuCores: 40)))
        let mbp2018 = try XCTUnwrap(MacCatalog.spec(forModelIdentifier: "MacBookPro15,1"))
        XCTAssertEqual(Set(mbp2018.coreConfigurations.map(\.cpuCores)), [6, 8])
    }

    func testPortsAndFeatures() throws {
        let m3 = try XCTUnwrap(MacCatalog.spec(forModelIdentifier: "Mac15,3"))
        XCTAssertEqual(m3.ports.thunderboltOrUSBC, 2)
        XCTAssertTrue(m3.ports.hdmi && m3.ports.sdCardReader && m3.ports.magSafe)
        let m2Air = try XCTUnwrap(MacCatalog.spec(forModelIdentifier: "Mac14,2"))
        XCTAssertTrue(m2Air.ports.magSafe)
        XCTAssertFalse(m2Air.ports.hdmi)
        let air2017 = try XCTUnwrap(MacCatalog.spec(forModelIdentifier: "MacBookAir7,2"))
        XCTAssertFalse(air2017.hasForceTouchTrackpad)
        XCTAssertEqual(air2017.ports.usbA, 2)
        let mbp2017 = try XCTUnwrap(MacCatalog.spec(forModelIdentifier: "MacBookPro14,1"))
        XCTAssertFalse(mbp2017.hasTouchBar)
        XCTAssertTrue(mbp2017.knownIssues.contains { $0.contains("Butterfly") })
        XCTAssertTrue(try XCTUnwrap(MacCatalog.spec(forModelIdentifier: "MacBookPro14,3")).knownIssues.contains { $0.contains("flexgate") })
        XCTAssertFalse(try XCTUnwrap(MacCatalog.spec(forModelIdentifier: "MacBookPro16,1")).knownIssues.contains { $0.contains("flexgate") })
    }

    func testActivationLockSupport() throws {
        XCTAssertFalse(try XCTUnwrap(MacCatalog.spec(forModelIdentifier: "MacBookPro14,1")).supportsActivationLock)
        XCTAssertFalse(try XCTUnwrap(MacCatalog.spec(forModelIdentifier: "MacBookAir7,2")).supportsActivationLock)
        XCTAssertTrue(try XCTUnwrap(MacCatalog.spec(forModelIdentifier: "MacBookPro15,2")).supportsActivationLock)
        XCTAssertTrue(try XCTUnwrap(MacCatalog.spec(forModelIdentifier: "MacBookAir9,1")).supportsActivationLock)
        XCTAssertTrue(try XCTUnwrap(MacCatalog.spec(forModelIdentifier: "Mac14,2")).supportsActivationLock)
    }

    func testSpecForHardwarePrefersIdentifier() {
        let hardware = HardwareInfo(modelIdentifier: "Mac14,7", modelName: "MacBook Air", chipName: "Apple M1")
        XCTAssertEqual(MacCatalog.spec(for: hardware)?.marketingName, "MacBook Pro (13-inch, M2, 2022)")
    }

    func testSpecForHardwareFallsBackToChipHeuristics() {
        let air = HardwareInfo(modelName: "MacBook Air", chipName: "Apple M1", isAppleSilicon: true)
        XCTAssertEqual(MacCatalog.spec(for: air)?.modelIdentifiers, ["MacBookAir10,1"])

        let binnedPro = HardwareInfo(modelName: "MacBook Pro", chipName: "Apple M1 Pro", isAppleSilicon: true,
                                     cpuPhysicalCores: 8, performanceCores: 6, efficiencyCores: 2, gpuCoreCount: 14)
        XCTAssertEqual(MacCatalog.spec(for: binnedPro)?.marketingName, "MacBook Pro (14-inch, 2021)")

        let ambiguous = HardwareInfo(modelName: "MacBook Pro", chipName: "Apple M1 Pro", isAppleSilicon: true,
                                     cpuPhysicalCores: 10, performanceCores: 8, efficiencyCores: 2, gpuCoreCount: 16)
        XCTAssertNil(MacCatalog.spec(for: ambiguous), "14-inch and 16-inch both ship 10/16; must not guess")

        XCTAssertNil(MacCatalog.spec(for: HardwareInfo(modelName: "MacBook Pro", cpuBrand: "Intel(R) Core(TM) i7")))
        XCTAssertNil(MacCatalog.spec(for: HardwareInfo()))
    }

    func testChipNormalization() {
        XCTAssertEqual(MacCatalog.normalizedChipFamily("Apple M2 Max"), "M2 Max")
        XCTAssertEqual(MacCatalog.normalizedChipFamily("M3"), "M3")
        XCTAssertNil(MacCatalog.normalizedChipFamily("Intel Core i5"))
        XCTAssertNil(MacCatalog.normalizedChipFamily(nil))
    }

    func testStorageLabel() {
        XCTAssertEqual(MacModelSpec.storageLabel(512), "512 GB")
        XCTAssertEqual(MacModelSpec.storageLabel(1024), "1 TB")
        XCTAssertEqual(MacModelSpec.storageLabel(1536), "1.5 TB")
    }
}

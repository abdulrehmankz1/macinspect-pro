import XCTest
@testable import MacInspectKit

final class ParsingTestsHealth: XCTestCase {
    // MARK: smartctl

    func testSmartctlAppleNVMe() throws {
        let smart = try XCTUnwrap(SmartctlParser.parse(ProbeFixture.data("probe_smartctl_apple_nvme")))
        XCTAssertEqual(smart.overallPassed, true)
        XCTAssertEqual(smart.percentageUsed, 3)
        XCTAssertEqual(smart.availableSparePercent, 100)
        XCTAssertEqual(smart.availableSpareThresholdPercent, 99)
        XCTAssertEqual(smart.mediaErrors, 0)
        XCTAssertEqual(smart.errorLogEntries, 0)
        XCTAssertEqual(smart.unsafeShutdowns, 27)
        XCTAssertEqual(smart.powerOnHours, 1876)
        XCTAssertEqual(smart.powerCycles, 412)
        XCTAssertEqual(smart.dataWrittenBytes, UInt64(43_210_876) * 512_000)
        XCTAssertEqual(smart.dataReadBytes, UInt64(54_321_987) * 512_000)
        XCTAssertEqual(smart.criticalWarning, 0)
        XCTAssertEqual(smart.temperatureCelsius, 33)
        XCTAssertEqual(smart.source, "smartctl 7.4")
    }

    func testSmartctlFallbacksAndFailures() throws {
        let statusOnly = try XCTUnwrap(SmartctlParser.parse(ProbeFixture.json("""
        {"smart_status": {"passed": false}, "temperature": {"current": 51}, "power_on_time": {"hours": 9000}}
        """)))
        XCTAssertEqual(statusOnly.overallPassed, false)
        XCTAssertNil(statusOnly.percentageUsed)
        XCTAssertEqual(statusOnly.source, "smartctl")

        XCTAssertNil(SmartctlParser.parse(Data()))
        XCTAssertNil(SmartctlParser.parse(ProbeFixture.json("garbage")))
        XCTAssertNil(SmartctlParser.parse(ProbeFixture.json("{\"smartctl\": {\"version\": [7, 4], \"exit_status\": 2}}")))
        XCTAssertNil(SmartctlParser.parse(ProbeFixture.json("{\"nvme_smart_health_information_log\": \"bad\"}")))
    }

    // MARK: IORegistry battery

    func testBatteryRegistryAppleSilicon() {
        let properties: [String: Any] = [
            "BatteryInstalled": true,
            "CycleCount": 212,
            "DesignCapacity": 6075,
            "AppleRawMaxCapacity": 5520,
            "AppleRawCurrentCapacity": 4470,
            "MaxCapacity": 100,
            "CurrentCapacity": 81,
            "IsCharging": true,
            "ExternalConnected": true,
            "FullyCharged": false,
            "Temperature": 3062,
            "Voltage": 12650,
            "AdapterDetails": ["Watts": 96, "Name": "96W USB-C Power Adapter"] as [String: Any]
        ]
        let info = BatteryRegistryParser.parse(properties, adapter: nil)
        XCTAssertTrue(info.isPresent)
        XCTAssertEqual(info.cycleCount, 212)
        XCTAssertEqual(info.designCapacitymAh, 6075)
        XCTAssertEqual(info.maxCapacitymAh, 5520)
        XCTAssertEqual(info.currentChargePercent, 81)
        XCTAssertEqual(info.isCharging, true)
        XCTAssertEqual(info.externalPowerConnected, true)
        XCTAssertEqual(info.fullyCharged, false)
        XCTAssertEqual(try XCTUnwrap(info.temperatureCelsius), 30.62, accuracy: 0.001)
        XCTAssertEqual(info.voltageMillivolts, 12650)
        XCTAssertEqual(info.adapterWatts, 96)
        XCTAssertEqual(info.adapterName, "96W USB-C Power Adapter")
    }

    func testBatteryRegistryIntel() {
        let properties: [String: Any] = [
            "CycleCount": 1043,
            "DesignCapacity": 8790,
            "MaxCapacity": 6120,
            "CurrentCapacity": 3060,
            "IsCharging": false,
            "ExternalConnected": false,
            "Temperature": 2950
        ]
        let info = BatteryRegistryParser.parse(properties, adapter: ["Watts": 60])
        XCTAssertTrue(info.isPresent)
        XCTAssertEqual(info.maxCapacitymAh, 6120)
        XCTAssertEqual(info.currentChargePercent, 50)
        XCTAssertNil(info.adapterWatts, "Adapter details are ignored when no external power is connected")
        XCTAssertNil(info.voltageMillivolts)
    }

    func testBatteryRegistryEmpty() {
        let info = BatteryRegistryParser.parse([:])
        XCTAssertTrue(info.isPresent)
        XCTAssertNil(info.cycleCount)
        XCTAssertNil(info.maxCapacitymAh)
        XCTAssertNil(info.currentChargePercent)
        XCTAssertNil(info.temperatureCelsius)
        XCTAssertNil(info.manufactureDate)
    }

    // MARK: Battery manufacture date

    private func ymd(_ date: Date?) -> [Int?] {
        guard let date else { return [] }
        let parts = BatteryRegistryParser.utcCalendar.dateComponents([.year, .month, .day], from: date)
        return [parts.year, parts.month, parts.day]
    }

    /// Packs a date the way Smart Battery gauges report it.
    private func packed(year: Int, month: Int, day: Int) -> Int {
        ((year - 1980) << 9) | (month << 5) | day
    }

    func testPackedManufactureDateDecoding() {
        XCTAssertEqual(packed(year: 2019, month: 6, day: 14), 20174)
        XCTAssertEqual(ymd(BatteryRegistryParser.decodePackedDate(20174)), [2019, 6, 14])
        XCTAssertEqual(ymd(BatteryRegistryParser.decodePackedDate(packed(year: 2017, month: 12, day: 31))), [2017, 12, 31])
        XCTAssertEqual(ymd(BatteryRegistryParser.decodePackedDate(packed(year: 2024, month: 2, day: 29))), [2024, 2, 29])
    }

    func testInvalidPackedManufactureDatesAreNil() {
        XCTAssertNil(BatteryRegistryParser.decodePackedDate(0))
        XCTAssertNil(BatteryRegistryParser.decodePackedDate(-1))
        XCTAssertNil(BatteryRegistryParser.decodePackedDate(0x1_0000))
        XCTAssertNil(BatteryRegistryParser.decodePackedDate(packed(year: 2019, month: 0, day: 14)), "Month 0")
        XCTAssertNil(BatteryRegistryParser.decodePackedDate(packed(year: 2019, month: 13, day: 14)), "Month 13")
        XCTAssertNil(BatteryRegistryParser.decodePackedDate(packed(year: 2019, month: 15, day: 1)), "Month 15")
        XCTAssertNil(BatteryRegistryParser.decodePackedDate(packed(year: 2019, month: 6, day: 0)), "Day 0")
        XCTAssertNil(BatteryRegistryParser.decodePackedDate(packed(year: 2019, month: 2, day: 30)), "30 February")
        XCTAssertNil(BatteryRegistryParser.decodePackedDate(packed(year: 2023, month: 2, day: 29)), "Not a leap year")
        XCTAssertNil(BatteryRegistryParser.decodePackedDate(packed(year: 1980, month: 1, day: 1)), "Implausible year")
    }

    func testBatteryFixtureManufactureDate() throws {
        let object = try JSONSerialization.jsonObject(with: ProbeFixture.data("probe_battery_intel"))
        let properties = try XCTUnwrap(object as? [String: Any])
        let intel = BatteryRegistryParser.parse(properties)
        XCTAssertEqual(ymd(intel.manufactureDate), [2019, 6, 14])
        XCTAssertEqual(intel.cycleCount, 312)
        XCTAssertEqual(intel.designCapacitymAh, 8790)

        XCTAssertNil(BatteryRegistryParser.parse(properties, isAppleSilicon: true).manufactureDate,
                     "Apple silicon date formats are undocumented and never decoded")
        XCTAssertNil(BatteryRegistryParser.parse(["ManufactureDate": "20174"]).manufactureDate, "Only numeric packed values")
        XCTAssertNil(BatteryRegistryParser.parse(["ManufactureDate": 0]).manufactureDate)
    }

    // MARK: SMC decoding

    func testSMCFourCharCodes() {
        XCTAssertEqual(SMCValueDecoder.fourCharCode("FNum"), 0x464E_756D)
        XCTAssertEqual(SMCValueDecoder.fourCharCode("flt "), 0x666C_7420)
        XCTAssertNil(SMCValueDecoder.fourCharCode("F0A"))
        XCTAssertEqual(SMCValueDecoder.typeName(0x6670_6532), "fpe2")
    }

    func testSMCDecoding() throws {
        let floatBits = Float(2317.5).bitPattern
        let littleEndian: [UInt8] = [0, 8, 16, 24].map { UInt8(truncatingIfNeeded: floatBits >> UInt32($0)) }
        XCTAssertEqual(try XCTUnwrap(SMCValueDecoder.decode(littleEndian, dataType: "flt ")), 2317.5, accuracy: 0.01)

        // fpe2: 1200 RPM × 4 = 4800 = 0x12C0, big-endian.
        XCTAssertEqual(SMCValueDecoder.decode([0x12, 0xC0], dataType: "fpe2"), 1200)
        XCTAssertEqual(SMCValueDecoder.decode([0x02], dataType: "ui8 "), 2)
        XCTAssertEqual(SMCValueDecoder.decode([0x01, 0x00], dataType: "ui16"), 256)
        XCTAssertEqual(SMCValueDecoder.decode([0xFF, 0x00], dataType: "sp78"), -1)
        XCTAssertNil(SMCValueDecoder.decode([0x01], dataType: "flt "))
        XCTAssertNil(SMCValueDecoder.decode([0x01, 0x02], dataType: "{fds"))
        XCTAssertNil(SMCValueDecoder.decode([], dataType: "fpe2"))
    }
}

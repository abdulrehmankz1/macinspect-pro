import Foundation

/// Maps `AppleSmartBattery` IORegistry properties (and optional adapter details) to `BatteryInfo`.
public enum BatteryRegistryParser {
    /// Apple silicon date fields are undocumented, so the manufacture date is only decoded from Intel gauges.
    public static func parse(_ properties: [String: Any], adapter: [String: Any]? = nil, isAppleSilicon: Bool = false) -> BatteryInfo {
        let design = ProfilerValue.int(properties["DesignCapacity"])
        let rawMax = ProfilerValue.int(properties["AppleRawMaxCapacity"])
        let rawCurrent = ProfilerValue.int(properties["AppleRawCurrentCapacity"])
        let maxCapacity = ProfilerValue.int(properties["MaxCapacity"])
        let currentCapacity = ProfilerValue.int(properties["CurrentCapacity"])
        // Apple Silicon reports MaxCapacity/CurrentCapacity as percentages; Intel reports mAh.
        let percentScale = (maxCapacity ?? 0) <= 100 && (design ?? 0) > 100

        var info = BatteryInfo(isPresent: ProfilerValue.bool(properties["BatteryInstalled"]) ?? true)
        info.cycleCount = ProfilerValue.int(properties["CycleCount"])
        info.designCapacitymAh = design
        info.maxCapacitymAh = rawMax ?? (percentScale ? nil : maxCapacity)
        info.currentChargePercent = chargePercent(
            current: currentCapacity, max: maxCapacity, rawCurrent: rawCurrent, rawMax: rawMax, percentScale: percentScale
        )
        info.isCharging = ProfilerValue.bool(properties["IsCharging"])
        info.externalPowerConnected = ProfilerValue.bool(properties["ExternalConnected"])
        info.fullyCharged = ProfilerValue.bool(properties["FullyCharged"])
        info.temperatureCelsius = ProfilerValue.int(properties["Temperature"]).map { Double($0) / 100 }
        info.voltageMillivolts = ProfilerValue.int(properties["Voltage"])
        info.manufactureDate = isAppleSilicon ? nil : manufactureDate(from: properties)

        if info.externalPowerConnected != false {
            let registryAdapter = ProfilerValue.dictionary(properties["AdapterDetails"])
            info.adapterWatts = ProfilerValue.int(adapter?["Watts"]) ?? ProfilerValue.int(registryAdapter?["Watts"])
            info.adapterName = ProfilerValue.string(adapter?["Name"]) ?? ProfilerValue.string(registryAdapter?["Name"])
        }
        return info
    }

    /// Plausible battery manufacture years; anything outside is treated as a misread.
    static let plausibleManufactureYears = 2008...2050

    static let utcCalendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? calendar.timeZone
        return calendar
    }()

    /// Reads the Intel gauge's top-level `ManufactureDate`; the battery serial is never read.
    static func manufactureDate(from properties: [String: Any]) -> Date? {
        guard let number = properties["ManufactureDate"] as? NSNumber else { return nil }
        return decodePackedDate(number.intValue)
    }

    /// Smart Battery packed date: day bits 0–4, month bits 5–8, years since 1980 bits 9–15.
    public static func decodePackedDate(_ raw: Int) -> Date? {
        guard raw > 0, raw <= 0xFFFF else { return nil }
        let day = raw & 0x1F
        let month = (raw >> 5) & 0x0F
        let year = 1980 + (raw >> 9)
        guard (1...12).contains(month), (1...31).contains(day), plausibleManufactureYears.contains(year) else { return nil }
        guard let date = utcCalendar.date(from: DateComponents(year: year, month: month, day: day)) else { return nil }
        // Reject impossible days such as 30 February, which the calendar would roll over.
        let check = utcCalendar.dateComponents([.year, .month, .day], from: date)
        guard check.year == year, check.month == month, check.day == day else { return nil }
        return date
    }

    private static func chargePercent(current: Int?, max: Int?, rawCurrent: Int?, rawMax: Int?, percentScale: Bool) -> Int? {
        if percentScale, let current { return clampPercent(current) }
        if let current, let max, max > 0 { return percent(current, of: max) }
        if let rawCurrent, let rawMax, rawMax > 0 { return percent(rawCurrent, of: rawMax) }
        return nil
    }

    private static func percent(_ value: Int, of total: Int) -> Int {
        ProfilerValue.clampedInt(Double(value) / Double(total) * 100, to: 0...100) ?? 0
    }

    private static func clampPercent(_ value: Int) -> Int {
        Swift.min(Swift.max(value, 0), 100)
    }
}

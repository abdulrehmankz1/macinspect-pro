import Foundation

public struct SPPowerSummary: Sendable, Hashable {
    /// nil when SPPowerDataType was not returned; false when returned without a battery section.
    public var batteryPresent: Bool?
    public var cycleCount: Int?
    /// e.g. "Good", "Normal", "Service Recommended".
    public var condition: String?
    public var maximumCapacityPercent: Int?
    public var stateOfChargePercent: Int?
    public var isCharging: Bool?
    public var fullyCharged: Bool?
    public var chargerConnected: Bool?
    public var chargerWatts: Int?
    public var chargerName: String?

    public init() {}
}

public enum SPPowerParser {
    public static func parse(_ data: Data) -> SPPowerSummary? {
        SystemProfilerDocument(data: data).flatMap { parse($0) }
    }

    public static func parse(_ document: SystemProfilerDocument) -> SPPowerSummary? {
        guard let items = document.items(.power) else { return nil }
        var summary = SPPowerSummary()
        var batteryFound = false

        for item in items {
            let name = ProfilerValue.string(item["_name"])?.lowercased() ?? ""
            if name == "spbattery_information" { batteryFound = true }

            if let health = ProfilerValue.dictionary(item["sppower_battery_health_info"]) {
                batteryFound = true
                summary.cycleCount = ProfilerValue.int(health["sppower_battery_cycle_count"])
                summary.condition = ProfilerValue.string(health["sppower_battery_health"]).map { condition($0) }
                summary.maximumCapacityPercent = ProfilerValue.int(health["sppower_battery_health_maximum_capacity"])
            }
            if let charge = ProfilerValue.dictionary(item["sppower_battery_charge_info"]) {
                batteryFound = true
                summary.stateOfChargePercent = ProfilerValue.int(charge["sppower_battery_state_of_charge"])
                summary.isCharging = ProfilerValue.bool(charge["sppower_battery_is_charging"]) ?? summary.isCharging
                summary.fullyCharged = ProfilerValue.bool(charge["sppower_battery_fully_charged"])
            }
            if name == "sppower_ac_charger_information" || item.keys.contains(where: { $0.hasPrefix("sppower_ac_charger") }) {
                summary.chargerConnected = ProfilerValue.bool(item["sppower_battery_charger_connected"])
                summary.chargerWatts = ProfilerValue.int(item["sppower_ac_charger_watts"])
                summary.chargerName = ProfilerValue.string(item["sppower_ac_charger_name"])
                    ?? ProfilerValue.string(item["sppower_charger_name"])
                if summary.isCharging == nil {
                    summary.isCharging = ProfilerValue.bool(item["sppower_battery_is_charging"])
                }
            }
        }
        summary.batteryPresent = batteryFound ? true : (items.isEmpty ? nil : false)
        return summary
    }

    private static func condition(_ raw: String) -> String {
        raw.lowercased().hasPrefix("sppower_")
            ? ProfilerValue.humanize(raw, strippingPrefixes: ["sppower_battery_health_", "sppower_"])
            : raw
    }
}

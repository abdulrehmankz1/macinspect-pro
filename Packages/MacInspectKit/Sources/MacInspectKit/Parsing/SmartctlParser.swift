import Foundation

public enum SmartctlParser {
    /// NVMe data units are 1000 × 512-byte blocks.
    public static let bytesPerDataUnit: UInt64 = 512_000

    /// Parses `smartctl -a -j <disk>`; nil when the output carries no health data.
    public static func parse(_ data: Data) -> SMARTDetails? {
        guard !data.isEmpty,
              let object = try? JSONSerialization.jsonObject(with: data),
              let root = object as? [String: Any] else { return nil }

        let log = ProfilerValue.dictionary(root["nvme_smart_health_information_log"]) ?? [:]
        let passed = ProfilerValue.dictionary(root["smart_status"]).flatMap { ProfilerValue.bool($0["passed"]) }
        guard !log.isEmpty || passed != nil else { return nil }

        let powerOnHours = ProfilerValue.int(log["power_on_hours"])
            ?? ProfilerValue.dictionary(root["power_on_time"]).flatMap { ProfilerValue.int($0["hours"]) }
        let temperature = ProfilerValue.int(log["temperature"])
            ?? ProfilerValue.dictionary(root["temperature"]).flatMap { ProfilerValue.int($0["current"]) }

        return SMARTDetails(
            overallPassed: passed,
            percentageUsed: ProfilerValue.int(log["percentage_used"]),
            availableSparePercent: ProfilerValue.int(log["available_spare"]),
            availableSpareThresholdPercent: ProfilerValue.int(log["available_spare_threshold"]),
            mediaErrors: ProfilerValue.int(log["media_errors"]),
            errorLogEntries: ProfilerValue.int(log["num_err_log_entries"]),
            unsafeShutdowns: ProfilerValue.int(log["unsafe_shutdowns"]),
            powerOnHours: powerOnHours,
            powerCycles: ProfilerValue.int(log["power_cycles"]) ?? ProfilerValue.int(root["power_cycle_count"]),
            dataWrittenBytes: bytes(fromUnits: log["data_units_written"]),
            dataReadBytes: bytes(fromUnits: log["data_units_read"]),
            criticalWarning: ProfilerValue.int(log["critical_warning"]),
            temperatureCelsius: temperature,
            source: sourceLabel(root)
        )
    }

    private static func bytes(fromUnits value: Any?) -> UInt64? {
        guard let units = ProfilerValue.uint64(value) else { return nil }
        let (product, overflow) = units.multipliedReportingOverflow(by: bytesPerDataUnit)
        return overflow ? nil : product
    }

    /// "smartctl 7.4" from `{"smartctl": {"version": [7, 4]}}`.
    private static func sourceLabel(_ root: [String: Any]) -> String {
        let version = (ProfilerValue.dictionary(root["smartctl"])?["version"] as? [Any]) ?? []
        let parts = version.compactMap { ProfilerValue.int($0) }
        return parts.isEmpty ? "smartctl" : "smartctl " + parts.map { String($0) }.joined(separator: ".")
    }
}

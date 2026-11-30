import Foundation

/// Shared factory so every evaluator stamps results consistently.
struct EvalResultFactory: Sendable {
    let isSimulated: Bool
    let timestamp: Date
    let source: ResultSource

    func make(
        _ id: String, _ area: InspectionArea, _ title: String, _ status: TestStatus, _ summary: String,
        evidence: [Evidence] = [], limitations: [String] = [], recommendation: String? = nil, critical: Bool = false
    ) -> CheckResult {
        CheckResult(
            id: id, area: area, title: title, status: status, summary: summary, evidence: evidence,
            limitations: limitations, recommendation: recommendation, isCritical: critical, source: source,
            isSimulated: isSimulated, timestamp: timestamp
        )
    }
}

enum EvalFormat {
    static func bytes(_ value: UInt64) -> String {
        ByteCountFormatter.string(fromByteCount: Int64(clamping: value), countStyle: .file)
    }

    static func number(_ value: Double, decimals: Int = 1) -> String {
        String(format: "%.\(decimals)f", value)
    }

    static func percent(_ value: Double) -> String {
        String(format: "%.1f%%", value)
    }

    /// "Mar 2021" in UTC so the same date reads identically everywhere.
    static func monthYear(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = BatteryRegistryParser.utcCalendar.timeZone
        formatter.dateFormat = "MMM yyyy"
        return formatter.string(from: date)
    }

    static func yesNo(_ value: Bool?) -> String {
        guard let value else { return "Not available" }
        return value ? "Yes" : "No"
    }

    static func onOff(_ value: Bool?) -> String {
        guard let value else { return "Not available" }
        return value ? "Enabled" : "Disabled"
    }

    static func list(_ values: [Int]) -> String {
        values.map { String($0) }.joined(separator: ", ")
    }
}

enum EvalStats {
    static func mean(_ values: [Double]) -> Double? {
        values.isEmpty ? nil : values.reduce(0, +) / Double(values.count)
    }

    /// Standard deviation divided by mean; nil when undefined.
    static func coefficientOfVariation(_ values: [Double]) -> Double? {
        guard values.count >= 3, let average = mean(values), average > 0 else { return nil }
        let variance = values.reduce(0) { $0 + ($1 - average) * ($1 - average) } / Double(values.count)
        return variance.squareRoot() / average
    }

    /// Fractional drop of the last third versus the first third (0.3 = 30% slower).
    static func lastThirdDrop(_ values: [Double]) -> Double? {
        guard values.count >= 3 else { return nil }
        let third = max(1, values.count / 3)
        guard let first = mean(Array(values.prefix(third))), let last = mean(Array(values.suffix(third))), first > 0 else {
            return nil
        }
        return (first - last) / first
    }
}

import Foundation

public struct Evidence: Codable, Sendable, Hashable {
    public var label: String
    public var value: String
    /// Sensitive values (serial numbers, hardware addresses) are redacted in UI and reports per privacy settings.
    public var isSensitive: Bool

    public init(_ label: String, _ value: String, isSensitive: Bool = false) {
        self.label = label
        self.value = value
        self.isSensitive = isSensitive
    }
}

public struct CheckResult: Codable, Sendable, Identifiable, Hashable {
    /// Stable dotted id, e.g. "battery.health" or "manual.keyboardKeys".
    public var id: String
    public var area: InspectionArea
    public var title: String
    public var status: TestStatus
    public var summary: String
    public var evidence: [Evidence]
    public var limitations: [String]
    public var recommendation: String?
    /// Critical checks (ownership, management, data-loss risks) dominate the purchase decision.
    public var isCritical: Bool
    public var source: ResultSource
    public var isSimulated: Bool
    public var timestamp: Date

    public init(
        id: String,
        area: InspectionArea,
        title: String,
        status: TestStatus,
        summary: String,
        evidence: [Evidence] = [],
        limitations: [String] = [],
        recommendation: String? = nil,
        isCritical: Bool = false,
        source: ResultSource = .automatic,
        isSimulated: Bool = false,
        timestamp: Date = Date()
    ) {
        self.id = id
        self.area = area
        self.title = title
        self.status = status
        self.summary = summary
        self.evidence = evidence
        self.limitations = limitations
        self.recommendation = recommendation
        self.isCritical = isCritical
        self.source = source
        self.isSimulated = isSimulated
        self.timestamp = timestamp
    }
}

public extension Array where Element == CheckResult {
    /// Worst status among completed and unknown checks, so an unreadable check is never hidden behind a pass.
    var rolledUpStatus: TestStatus {
        guard !isEmpty else { return .notTested }
        let decisive = filter { $0.status.isCompleted || $0.status == .unknown }
        if decisive.isEmpty {
            return allSatisfy { $0.status == .notSupported } ? .notSupported : .notTested
        }
        return decisive.max { $0.status.severity < $1.status.severity }?.status ?? .notTested
    }
}

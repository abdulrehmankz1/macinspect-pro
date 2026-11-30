import Foundation

public enum Redaction {
    /// Applies the chosen privacy level to a serial number or other identifier.
    public static func apply(_ value: String?, privacy: SerialPrivacy) -> String {
        guard let value, !value.isEmpty else { return "Not available" }
        switch privacy {
        case .hidden: return "Hidden"
        case .full: return value
        case .masked:
            guard value.count > 4 else { return String(repeating: "•", count: value.count) }
            return String(repeating: "•", count: value.count - 4) + value.suffix(4)
        }
    }

    /// Evidence label used for configuration profile names (organization names).
    public static let profileLabel = "Profile"

    /// Names reveal the owning organization, so anything short of full disclosure hides them entirely.
    public static func displayName(_ value: String, privacy: SerialPrivacy) -> String {
        privacy == .full ? value : "Redacted"
    }

    public static func display(_ evidence: Evidence, privacy: SerialPrivacy) -> String {
        guard evidence.isSensitive else { return evidence.value }
        return evidence.label == profileLabel ? displayName(evidence.value, privacy: privacy) : apply(evidence.value, privacy: privacy)
    }
}

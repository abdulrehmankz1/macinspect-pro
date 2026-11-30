import Foundation

public enum CsrutilParser {
    /// Parses `csrutil status`. A custom (partially disabled) configuration counts as not enabled.
    public static func parse(_ output: String) -> Bool? {
        guard let line = output.split(whereSeparator: \.isNewline)
            .first(where: { $0.lowercased().contains("system integrity protection status") }) else { return nil }
        let status = line.lowercased()
        if status.contains("custom configuration") || status.contains("unknown") { return false }
        if status.contains("disabled") { return false }
        if status.contains("enabled") { return true }
        return nil
    }
}

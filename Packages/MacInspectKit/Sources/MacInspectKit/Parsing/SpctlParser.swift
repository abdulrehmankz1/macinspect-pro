import Foundation

public enum SpctlParser {
    /// Parses `spctl --status`: "assessments enabled" / "assessments disabled".
    public static func parse(_ output: String) -> Bool? {
        let lower = output.lowercased()
        if lower.contains("assessments enabled") { return true }
        if lower.contains("assessments disabled") { return false }
        return nil
    }
}

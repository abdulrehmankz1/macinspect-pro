import Foundation

public enum FdesetupParser {
    /// Parses `fdesetup status`, e.g. "FileVault is On." or "FileVault is Off, but will be enabled after the next restart."
    public static func parse(_ output: String) -> Bool? {
        for line in output.split(whereSeparator: \.isNewline) {
            let lower = line.lowercased().trimmingCharacters(in: .whitespaces)
            if lower.hasPrefix("filevault is on") { return true }
            if lower.hasPrefix("filevault is off") { return false }
        }
        return nil
    }
}

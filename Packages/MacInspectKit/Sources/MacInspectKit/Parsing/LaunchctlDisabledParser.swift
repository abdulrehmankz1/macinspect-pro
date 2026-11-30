import Foundation

public enum LaunchctlDisabledParser {
    /// Parses `launchctl print-disabled system` into label → isEnabled.
    /// Newer macOS prints `=> enabled/disabled`; older releases print `=> false/true` (the "disabled" flag).
    public static func parse(_ output: String) -> [String: Bool] {
        var services: [String: Bool] = [:]
        for line in output.split(whereSeparator: \.isNewline) {
            guard let arrow = line.range(of: "=>") else { continue }
            let label = line[..<arrow.lowerBound]
                .trimmingCharacters(in: .whitespaces)
                .trimmingCharacters(in: CharacterSet(charactersIn: "\""))
            let value = line[arrow.upperBound...].trimmingCharacters(in: .whitespaces).lowercased()
            guard !label.isEmpty else { continue }
            switch value {
            case "enabled", "false": services[label] = true
            case "disabled", "true": services[label] = false
            default: continue
            }
        }
        return services
    }
}

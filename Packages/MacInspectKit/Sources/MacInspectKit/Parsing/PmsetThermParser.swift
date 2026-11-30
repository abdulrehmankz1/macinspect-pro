import Foundation

public enum PmsetThermParser {
    /// Parses `pmset -g therm` for "CPU_Speed_Limit = N"; nil when no limit has been recorded.
    public static func parse(_ output: String) -> Int? {
        for line in output.split(whereSeparator: \.isNewline) where line.contains("CPU_Speed_Limit") {
            guard let equals = line.firstIndex(of: "=") else { continue }
            if let value = Int(line[line.index(after: equals)...].trimmingCharacters(in: .whitespaces)) {
                return value
            }
        }
        return nil
    }
}

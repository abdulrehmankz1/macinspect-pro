import Foundation

public enum ThermalProbe {
    public static func currentLevel() -> ThermalLevel {
        switch ProcessInfo.processInfo.thermalState {
        case .nominal: return .nominal
        case .fair: return .fair
        case .serious: return .serious
        case .critical: return .critical
        @unknown default: return .unknown
        }
    }

    /// Intel-only `pmset -g therm` CPU speed limit; nil when none has been recorded.
    public static func cpuSpeedLimitPercent(errors: inout [String]) async -> Int? {
        let result = await CommandRunner.run(.pmsetThermal, timeout: 10)
        guard result.succeeded else {
            errors.append(result.failureDescription("pmset thermal status"))
            return nil
        }
        return PmsetThermParser.parse(result.stdout)
    }
}

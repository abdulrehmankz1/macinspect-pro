import Foundation

/// Offline catalog of MacBook Air / MacBook Pro models (2017–2024) used for spec comparison.
public enum MacCatalog {
    public static let all: [MacModelSpec] = intelMacBookPro + intelMacBookAir + appleSiliconMacBookPro + appleSiliconMacBookAir

    private static let index: [String: MacModelSpec] = {
        var map: [String: MacModelSpec] = [:]
        for spec in all {
            for identifier in spec.modelIdentifiers where map[identifier.lowercased()] == nil {
                map[identifier.lowercased()] = spec
            }
        }
        return map
    }()

    public static func spec(forModelIdentifier id: String) -> MacModelSpec? {
        let key = id.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !key.isEmpty else { return nil }
        return index[key]
    }

    /// Matches by model identifier first, then by chip + product line + core counts when that is unambiguous.
    public static func spec(for hardware: HardwareInfo) -> MacModelSpec? {
        if let id = hardware.modelIdentifier, let spec = spec(forModelIdentifier: id) {
            return spec
        }
        guard let chip = normalizedChipFamily(hardware.chipName) else { return nil }
        var candidates = all.filter { chipFamilies(of: $0).contains(chip) }
        if let line = productLine(of: hardware.modelName) {
            candidates = candidates.filter { $0.marketingName.hasPrefix(line) }
        }
        if candidates.count > 1 {
            let narrowed = candidates.filter { spec in
                spec.coreConfigurations.contains { config in
                    matches(config, cpu: hardware.cpuPhysicalCores, performance: hardware.performanceCores,
                            efficiency: hardware.efficiencyCores, gpu: hardware.gpuCoreCount)
                }
            }
            if !narrowed.isEmpty { candidates = narrowed }
        }
        return candidates.count == 1 ? candidates[0] : nil
    }

    /// "Apple M1 Pro" → "M1 Pro"; nil for empty or non-Apple-silicon names.
    static func normalizedChipFamily(_ name: String?) -> String? {
        guard var value = name?.trimmingCharacters(in: .whitespacesAndNewlines), !value.isEmpty else { return nil }
        if value.lowercased().hasPrefix("apple ") { value = String(value.dropFirst(6)) }
        guard value.hasPrefix("M"), value.count >= 2 else { return nil }
        return value
    }

    /// Splits combined families such as "M1 Pro or M1 Max".
    static func chipFamilies(of spec: MacModelSpec) -> [String] {
        spec.chipFamily.components(separatedBy: " or ").map { $0.trimmingCharacters(in: .whitespaces) }
    }

    private static func productLine(of modelName: String?) -> String? {
        guard let name = modelName?.lowercased() else { return nil }
        if name.contains("macbook air") { return "MacBook Air" }
        if name.contains("macbook pro") { return "MacBook Pro" }
        return nil
    }

    /// Unreported counts (nil) are not held against a configuration.
    static func matches(
        _ config: MacModelSpec.CoreConfiguration, cpu: Int?, performance: Int?, efficiency: Int?, gpu: Int?
    ) -> Bool {
        if let cpu, cpu != config.cpuCores { return false }
        if let expected = config.performanceCores, let performance, expected != performance { return false }
        if let expected = config.efficiencyCores, let efficiency, expected != efficiency { return false }
        if let expected = config.gpuCores, let gpu, expected != gpu { return false }
        return true
    }
}

public extension MacModelSpec {
    /// True for T2 and Apple silicon Macs, the only Macs where Activation Lock exists.
    var supportsActivationLock: Bool {
        isAppleSilicon || modelIdentifiers.contains { MacCatalog.t2Identifiers.contains($0) }
    }

    /// Display-friendly storage label, e.g. "512 GB" or "1 TB".
    static func storageLabel(_ gigabytes: Int) -> String {
        if gigabytes >= 1024 {
            let terabytes = Double(gigabytes) / 1024
            return terabytes == terabytes.rounded() ? "\(Int(terabytes)) TB" : String(format: "%.1f TB", terabytes)
        }
        return "\(gigabytes) GB"
    }
}

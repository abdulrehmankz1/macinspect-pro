import Foundation

public struct SysctlFacts: Sendable, Hashable {
    public var modelIdentifier: String?
    public var cpuBrand: String?
    public var physicalCores: Int?
    public var logicalCores: Int?
    public var performanceCores: Int?
    public var efficiencyCores: Int?
    public var memoryBytes: UInt64?
    public var osProductVersion: String?
    public var osBuild: String?
    /// True when this process runs under Rosetta 2.
    public var isTranslated: Bool?
    /// Hardware architecture, correct even under Rosetta.
    public var isAppleSiliconHardware: Bool

    public init(isAppleSiliconHardware: Bool = false) {
        self.isAppleSiliconHardware = isAppleSiliconHardware
    }
}

public enum SysctlProbe {
    public static func read() -> SysctlFacts {
        var facts = SysctlFacts(isAppleSiliconHardware: integer("hw.optional.arm64") == 1)
        facts.modelIdentifier = string("hw.model")
        facts.cpuBrand = string("machdep.cpu.brand_string")
        facts.physicalCores = integer("hw.physicalcpu").map { Int($0) }
        facts.logicalCores = integer("hw.logicalcpu").map { Int($0) }
        if facts.isAppleSiliconHardware {
            facts.performanceCores = integer("hw.perflevel0.physicalcpu").map { Int($0) }
            facts.efficiencyCores = integer("hw.perflevel1.physicalcpu").map { Int($0) }
        }
        facts.memoryBytes = integer("hw.memsize").flatMap { UInt64(exactly: $0) }
        facts.osProductVersion = string("kern.osproductversion")
        facts.osBuild = string("kern.osversion")
        facts.isTranslated = integer("sysctl.proc_translated").map { $0 == 1 }
        return facts
    }

    public static func string(_ name: String) -> String? {
        var size = 0
        guard sysctlbyname(name, nil, &size, nil, 0) == 0, size > 0 else { return nil }
        var buffer = [UInt8](repeating: 0, count: size)
        guard sysctlbyname(name, &buffer, &size, nil, 0) == 0 else { return nil }
        let text = String(decoding: buffer.prefix { $0 != 0 }, as: UTF8.self)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return text.isEmpty ? nil : text
    }

    /// Reads 32- or 64-bit integer sysctls.
    public static func integer(_ name: String) -> Int64? {
        var size = 0
        guard sysctlbyname(name, nil, &size, nil, 0) == 0 else { return nil }
        switch size {
        case MemoryLayout<Int32>.size:
            var value: Int32 = 0
            guard sysctlbyname(name, &value, &size, nil, 0) == 0 else { return nil }
            return Int64(value)
        case MemoryLayout<Int64>.size:
            var value: Int64 = 0
            guard sysctlbyname(name, &value, &size, nil, 0) == 0 else { return nil }
            return value
        default:
            return nil
        }
    }
}

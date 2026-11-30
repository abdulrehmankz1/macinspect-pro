import Foundation

public struct SPHardwareSummary: Sendable, Hashable {
    public var modelName: String?
    public var modelIdentifier: String?
    public var modelNumber: String?
    /// Apple Silicon chip, e.g. "Apple M1 Pro".
    public var chipType: String?
    /// Intel CPU description, e.g. "8-Core Intel Core i9".
    public var cpuType: String?
    public var totalCores: Int?
    public var performanceCores: Int?
    public var efficiencyCores: Int?
    public var memoryBytes: UInt64?
    public var serialNumber: String?
    public var bootROMVersion: String?
    public var osLoaderVersion: String?
    public var activationLockRaw: String?
    public var activationLockEnabled: Bool?

    public var firmwareVersion: String? { bootROMVersion ?? osLoaderVersion }

    public init() {}
}

public enum SPHardwareParser {
    public static func parse(_ data: Data) -> SPHardwareSummary? {
        SystemProfilerDocument(data: data).flatMap { parse($0) }
    }

    public static func parse(_ document: SystemProfilerDocument) -> SPHardwareSummary? {
        guard let item = document.items(.hardware)?.first else { return nil }
        var summary = SPHardwareSummary()
        summary.modelName = ProfilerValue.string(item["machine_name"])
        summary.modelIdentifier = ProfilerValue.string(item["machine_model"])
        summary.modelNumber = ProfilerValue.string(item["model_number"])
        summary.chipType = ProfilerValue.string(item["chip_type"])
        summary.cpuType = ProfilerValue.string(item["cpu_type"])
        summary.serialNumber = ProfilerValue.string(item["serial_number"])
        summary.bootROMVersion = ProfilerValue.string(item["boot_rom_version"])
        summary.osLoaderVersion = ProfilerValue.string(item["os_loader_version"])
        summary.memoryBytes = ProfilerValue.string(item["physical_memory"]).flatMap(ProfilerValue.binaryBytes)
        applyProcessors(item["number_processors"], to: &summary)

        if let raw = ProfilerValue.string(item["activation_lock_status"]) {
            summary.activationLockRaw = raw
            summary.activationLockEnabled = ProfilerValue.bool(raw)
        }
        return summary
    }

    /// Intel reports an integer; Apple Silicon reports "proc total:performance:efficiency".
    private static func applyProcessors(_ value: Any?, to summary: inout SPHardwareSummary) {
        if let text = value as? String, text.lowercased().hasPrefix("proc") {
            let parts = text.dropFirst(4)
                .split(separator: ":")
                .compactMap { Int($0.trimmingCharacters(in: .whitespaces)) }
            summary.totalCores = parts.first
            if parts.count > 2 {
                summary.performanceCores = parts[1]
                summary.efficiencyCores = parts[2]
            }
        } else {
            summary.totalCores = ProfilerValue.int(value)
        }
    }
}

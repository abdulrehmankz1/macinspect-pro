import Foundation

public struct SPiBridgeSummary: Sendable, Hashable {
    /// e.g. "Apple T2 Security Chip".
    public var modelName: String?
    /// Normalized to "Full Security", "Medium Security", "No Security", or the raw value.
    public var secureBootPolicy: String?

    public init(modelName: String? = nil, secureBootPolicy: String? = nil) {
        self.modelName = modelName; self.secureBootPolicy = secureBootPolicy
    }

    public var hasT1OrT2: Bool {
        guard let model = modelName?.uppercased() else { return false }
        return model.contains("T1") || model.contains("T2")
    }
}

public enum SPiBridgeParser {
    public static func parse(_ data: Data) -> SPiBridgeSummary? {
        SystemProfilerDocument(data: data).flatMap { parse($0) }
    }

    /// nil when the type is absent or empty (Intel Macs without a T1/T2 chip).
    public static func parse(_ document: SystemProfilerDocument) -> SPiBridgeSummary? {
        guard let item = document.items(.iBridge)?.first else { return nil }
        let model = ProfilerValue.string(item["ibridge_model_name"])
        let policyKey = item.keys.sorted().first { $0.lowercased().contains("secure_boot") }
        let policy = policyKey.flatMap { ProfilerValue.string(item[$0]) }.map { normalizePolicy($0) }
        guard model != nil || policy != nil else { return nil }
        return SPiBridgeSummary(modelName: model, secureBootPolicy: policy)
    }

    public static func normalizePolicy(_ raw: String) -> String {
        let lower = raw.lowercased()
        if lower.contains("full") { return "Full Security" }
        if lower.contains("medium") { return "Medium Security" }
        if lower.contains("reduced") { return "Reduced Security" }
        if lower.contains("permissive") { return "Permissive Security" }
        if lower.contains("no security") || lower.hasSuffix("_none") || lower == "none" || lower.hasSuffix("_off") {
            return "No Security"
        }
        return raw
    }
}

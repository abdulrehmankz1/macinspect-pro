import Foundation

public struct SPGPUSummary: Sendable, Hashable {
    public var name: String
    public var coreCount: Int?
    public var vendor: String?
    /// True for GPUs on the SoC/internal bus ("spdisplays_builtin").
    public var isIntegrated: Bool?

    public init(name: String, coreCount: Int? = nil, vendor: String? = nil, isIntegrated: Bool? = nil) {
        self.name = name; self.coreCount = coreCount; self.vendor = vendor; self.isIntegrated = isIntegrated
    }
}

public struct SPDisplaysSummary: Sendable, Hashable {
    public var gpus: [SPGPUSummary]
    public var displays: [DisplayInfo]

    public init(gpus: [SPGPUSummary] = [], displays: [DisplayInfo] = []) {
        self.gpus = gpus; self.displays = displays
    }
}

public enum SPDisplaysParser {
    public static func parse(_ data: Data) -> SPDisplaysSummary? {
        SystemProfilerDocument(data: data).flatMap { parse($0) }
    }

    public static func parse(_ document: SystemProfilerDocument) -> SPDisplaysSummary? {
        guard let items = document.items(.displays) else { return nil }
        var summary = SPDisplaysSummary()
        var seenDisplayIDs = Set<String>()

        for gpu in items {
            if let name = ProfilerValue.string(gpu["sppci_model"]) ?? ProfilerValue.string(gpu["_name"]) {
                let bus = ProfilerValue.string(gpu["sppci_bus"])?.lowercased()
                summary.gpus.append(SPGPUSummary(
                    name: name,
                    coreCount: ProfilerValue.int(gpu["sppci_cores"]),
                    vendor: ProfilerValue.string(gpu["spdisplays_vendor"]).map {
                        ProfilerValue.humanize($0, strippingPrefixes: ["sppci_vendor_", "spdisplays_vendor_"])
                    },
                    isIntegrated: bus.map { $0.contains("builtin") }
                ))
            }
            for screen in ProfilerValue.dictionaries(gpu["spdisplays_ndrvs"]) {
                if let id = ProfilerValue.string(screen["_spdisplays_displayID"]), !seenDisplayIDs.insert(id).inserted {
                    continue
                }
                if let info = displayInfo(from: screen) { summary.displays.append(info) }
            }
        }
        return summary
    }

    private static func displayInfo(from screen: [String: Any]) -> DisplayInfo? {
        guard let name = ProfilerValue.string(screen["_name"]) else { return nil }
        let pixelSource = ProfilerValue.string(screen["_spdisplays_pixels"])
            ?? ProfilerValue.string(screen["spdisplays_pixels"])
            ?? ProfilerValue.string(screen["spdisplays_pixelresolution"])
        let pixels = pixelSource.map(ProfilerValue.integers(in:)) ?? []
        let rawType = ProfilerValue.string(screen["spdisplays_display_type"])

        return DisplayInfo(
            name: name,
            isBuiltIn: isBuiltIn(screen, name: name, type: rawType),
            pixelWidth: pixels.count >= 2 ? pixels[0] : nil,
            pixelHeight: pixels.count >= 2 ? pixels[1] : nil,
            refreshRateHz: refreshRate(screen),
            supportsEDR: nil,
            displayType: rawType.map { ProfilerValue.humanize($0, strippingPrefixes: ["spdisplays_"]) }
        )
    }

    private static func isBuiltIn(_ screen: [String: Any], name: String, type: String?) -> Bool {
        if let connection = ProfilerValue.string(screen["spdisplays_connection_type"])?.lowercased() {
            return connection.contains("internal")
        }
        let loweredType = type?.lowercased() ?? ""
        if loweredType.contains("built-in") || loweredType.contains("built_in") || loweredType.contains("builtin") {
            return true
        }
        let loweredName = name.lowercased()
        return loweredName == "color lcd" || loweredName.hasPrefix("built-in")
    }

    /// Reads "1512 x 982 @ 120.00Hz"; nil when no rate is given.
    private static func refreshRate(_ screen: [String: Any]) -> Double? {
        for key in ["_spdisplays_resolution", "spdisplays_resolution"] {
            guard let text = ProfilerValue.string(screen[key]), let at = text.range(of: "@") else { continue }
            if let rate = ProfilerValue.firstDecimal(in: String(text[at.upperBound...])), rate > 0 { return rate }
        }
        return nil
    }
}

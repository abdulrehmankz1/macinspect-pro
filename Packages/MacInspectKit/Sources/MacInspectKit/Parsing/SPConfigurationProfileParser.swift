import Foundation

public struct ConfigurationProfilesSummary: Sendable, Hashable {
    public var count: Int
    public var names: [String]

    public init(count: Int = 0, names: [String] = []) {
        self.count = count; self.names = names
    }
}

public enum SPConfigurationProfileParser {
    public static func parse(_ data: Data) -> ConfigurationProfilesSummary? {
        SystemProfilerDocument(data: data).flatMap { parse($0) }
    }

    /// Profiles are dictionaries carrying `spconfigprofile_profile_*` keys; their payload children are not counted.
    public static func parse(_ document: SystemProfilerDocument) -> ConfigurationProfilesSummary? {
        guard let groups = document.items(.configurationProfile) else { return nil }
        var names: [String] = []
        collect(groups, into: &names)
        if names.isEmpty {
            names = groups.flatMap(ProfilerValue.children(of:)).compactMap { ProfilerValue.string($0["_name"]) }
        }
        return ConfigurationProfilesSummary(count: names.count, names: names)
    }

    private static func collect(_ items: [[String: Any]], into names: inout [String]) {
        for item in items {
            if isProfile(item) {
                names.append(ProfilerValue.string(item["_name"])
                    ?? ProfilerValue.string(item["spconfigprofile_profile_identifier"])
                    ?? "Unnamed profile")
            } else {
                collect(ProfilerValue.children(of: item), into: &names)
            }
        }
    }

    private static func isProfile(_ item: [String: Any]) -> Bool {
        item.keys.contains { $0.hasPrefix("spconfigprofile_profile_") || $0 == "spconfigprofile_organization" }
    }
}

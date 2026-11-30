import Foundation

public enum SPMemoryParser {
    /// Memory technology, e.g. "LPDDR5"; nil when absent.
    public static func parse(_ data: Data) -> String? {
        SystemProfilerDocument(data: data).flatMap { parse($0) }
    }

    public static func parse(_ document: SystemProfilerDocument) -> String? {
        guard let items = document.items(.memory) else { return nil }
        return firstType(in: items)
    }

    private static func firstType(in items: [[String: Any]]) -> String? {
        for item in items {
            if let type = ProfilerValue.string(item["dimm_type"]), type.lowercased() != "empty" {
                return type
            }
            if let nested = firstType(in: ProfilerValue.children(of: item)) {
                return nested
            }
        }
        return nil
    }
}

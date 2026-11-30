import Foundation

/// Shared value formatting so every screen presents numbers the same way.
enum Format {
    static let unavailable = "Not available"

    static func bytes(_ value: UInt64) -> String {
        ByteCountFormatter.string(fromByteCount: Int64(clamping: value), countStyle: .file)
    }

    static func bytes(_ value: UInt64?) -> String {
        value.map { bytes($0) } ?? unavailable
    }

    static func number(_ value: Double, fractionDigits: Int = 1) -> String {
        value.formatted(.number.precision(.fractionLength(0...fractionDigits)))
    }

    static func percent(_ value: Int?) -> String {
        value.map { "\($0)%" } ?? unavailable
    }

    static func flag(_ value: Bool?, yes: String = "Yes", no: String = "No") -> String {
        value.map { $0 ? yes : no } ?? unavailable
    }

    static func text(_ value: String?) -> String {
        guard let value, !value.isEmpty else { return unavailable }
        return value
    }

    static func diskSize(megabytes: Int) -> String {
        megabytes >= 1024 ? "\(megabytes / 1024) GB" : "\(megabytes) MB"
    }

    static func timestamp(_ date: Date) -> String {
        date.formatted(date: .abbreviated, time: .shortened)
    }
}

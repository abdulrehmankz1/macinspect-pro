import Foundation

/// Lenient converters for system_profiler, IORegistry and smartctl values whose types vary across macOS versions.
enum ProfilerValue {
    static func string(_ value: Any?) -> String? {
        if let text = value as? String {
            let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? nil : trimmed
        }
        if let number = value as? NSNumber { return number.stringValue }
        return nil
    }

    static func int(_ value: Any?) -> Int? {
        if let number = value as? NSNumber { return number.intValue }
        guard let text = string(value) else { return nil }
        return firstInteger(in: text)
    }

    static func uint64(_ value: Any?) -> UInt64? {
        if let number = value as? NSNumber { return number.int64Value >= 0 ? number.uint64Value : nil }
        guard let text = string(value), let first = firstInteger(in: text) else { return nil }
        return UInt64(exactly: first)
    }

    static func double(_ value: Any?) -> Double? {
        if let number = value as? NSNumber { return number.doubleValue }
        guard let text = string(value) else { return nil }
        return firstDecimal(in: text)
    }

    /// Accepts JSON booleans and tokens such as "Yes", "TRUE", "attrib_on", "spdisplays_yes", "activation_lock_enabled".
    static func bool(_ value: Any?) -> Bool? {
        if let number = value as? NSNumber { return number.boolValue }
        guard let text = string(value)?.lowercased() else { return nil }
        let token = text.split(whereSeparator: { $0 == "_" || $0 == " " }).last.map { String($0) } ?? text
        switch token {
        case "yes", "true", "on", "enabled", "1": return true
        case "no", "false", "off", "disabled", "0": return false
        default: return nil
        }
    }

    static func integers(in text: String) -> [Int] {
        var results: [Int] = []
        var current = ""
        for character in text {
            if character.isASCII && character.isNumber {
                current.append(character)
            } else if !current.isEmpty {
                if let value = Int(current) { results.append(value) }
                current = ""
            }
        }
        if !current.isEmpty, let value = Int(current) { results.append(value) }
        return results
    }

    static func firstInteger(in text: String) -> Int? {
        integers(in: text.replacingOccurrences(of: ",", with: "")).first
    }

    static func firstDecimal(in text: String) -> Double? {
        var current = ""
        for character in text {
            if character.isASCII && character.isNumber {
                current.append(character)
            } else if character == ".", !current.isEmpty, !current.contains(".") {
                current.append(character)
            } else if !current.isEmpty {
                break
            }
        }
        if current.hasSuffix(".") { current.removeLast() }
        guard let value = Double(current), value.isFinite else { return nil }
        return value
    }

    /// Rounds and clamps external numbers before Int conversion; nil for NaN/infinity so nothing can trap.
    static func clampedInt(_ value: Double, to range: ClosedRange<Int>) -> Int? {
        guard value.isFinite else { return nil }
        let clamped = Swift.min(Swift.max(value.rounded(), Double(range.lowerBound)), Double(range.upperBound))
        return Int(exactly: clamped)
    }

    /// "16 GB" → bytes using binary units (RAM sizes).
    static func binaryBytes(_ text: String) -> UInt64? {
        scaledBytes(text, base: 1024)
    }

    /// "500.28 GB" → bytes using decimal units (storage sizes).
    static func decimalBytes(_ text: String) -> UInt64? {
        scaledBytes(text, base: 1000)
    }

    private static func scaledBytes(_ text: String, base: Double) -> UInt64? {
        guard let value = firstDecimal(in: text) else { return nil }
        let upper = text.uppercased()
        let exponent: Double
        if upper.contains("TB") { exponent = 4 }
        else if upper.contains("GB") { exponent = 3 }
        else if upper.contains("MB") { exponent = 2 }
        else if upper.contains("KB") { exponent = 1 }
        else { return nil }
        let bytes = value * pow(base, exponent)
        guard bytes.isFinite, bytes >= 0, bytes < Double(UInt64.max) else { return nil }
        return UInt64(bytes.rounded())
    }

    static func dictionary(_ value: Any?) -> [String: Any]? {
        value as? [String: Any]
    }

    static func dictionaries(_ value: Any?) -> [[String: Any]] {
        (value as? [Any])?.compactMap { $0 as? [String: Any] } ?? []
    }

    static func children(of item: [String: Any]) -> [[String: Any]] {
        dictionaries(item["_items"])
    }

    /// "spdisplays_built-in-liquid-retina-xdr" → "Built In Liquid Retina XDR".
    static func humanize(_ raw: String, strippingPrefixes prefixes: [String]) -> String {
        var text = raw
        for prefix in prefixes where text.lowercased().hasPrefix(prefix.lowercased()) {
            text = String(text.dropFirst(prefix.count))
            break
        }
        let acronyms: Set<String> = ["lcd", "xdr", "led", "oled", "hdr", "usb", "ssd", "nvme", "ac", "dc"]
        let words = text
            .replacingOccurrences(of: "retinalcd", with: "retina lcd", options: .caseInsensitive)
            .split(whereSeparator: { $0 == "_" || $0 == "-" || $0 == " " })
            .map { word -> String in
                let lower = word.lowercased()
                if acronyms.contains(lower) { return lower.uppercased() }
                return lower.prefix(1).uppercased() + lower.dropFirst()
            }
        return words.isEmpty ? raw : words.joined(separator: " ")
    }
}

import Foundation

/// Decodes raw SMC key bytes. Pure helper; nothing here talks to hardware.
public enum SMCValueDecoder {
    /// Packs a four-character code such as "F0Ac" or "flt " into its UInt32 form.
    public static func fourCharCode(_ text: String) -> UInt32? {
        let bytes = Array(text.utf8)
        guard bytes.count == 4 else { return nil }
        return bytes.reduce(UInt32(0)) { ($0 << 8) | UInt32($1) }
    }

    public static func typeName(_ code: UInt32) -> String {
        let bytes: [UInt8] = [24, 16, 8, 0].map { UInt8(truncatingIfNeeded: code >> UInt32($0)) }
        return String(decoding: bytes, as: UTF8.self)
    }

    public static func decode(_ bytes: [UInt8], dataType: UInt32) -> Double? {
        decode(bytes, dataType: typeName(dataType))
    }

    /// Supports `flt ` (Apple Silicon, little-endian Float32), `fpXY`/`spXY` fixed point (Intel, big-endian) and `ui8 /ui16/ui32`.
    public static func decode(_ bytes: [UInt8], dataType: String) -> Double? {
        let value: Double?
        switch dataType {
        case "flt ":
            guard bytes.count >= 4 else { return nil }
            let bits = UInt32(bytes[0]) | (UInt32(bytes[1]) << 8) | (UInt32(bytes[2]) << 16) | (UInt32(bytes[3]) << 24)
            value = Double(Float(bitPattern: bits))
        case "ui8 ":
            value = bytes.first.map { Double($0) }
        case "ui16":
            value = bigEndian(bytes, count: 2).map { Double($0) }
        case "ui32":
            value = bigEndian(bytes, count: 4).map { Double($0) }
        default:
            value = fixedPoint(bytes, dataType: dataType)
        }
        guard let value, value.isFinite else { return nil }
        return value
    }

    private static func fixedPoint(_ bytes: [UInt8], dataType: String) -> Double? {
        let characters = Array(dataType)
        guard characters.count == 4,
              let fractionBits = Int(String(characters[3]), radix: 16),
              let raw = bigEndian(bytes, count: 2) else { return nil }
        let scale = Double(1 << fractionBits)
        switch String(characters[0...1]) {
        case "fp": return Double(raw) / scale
        case "sp": return Double(Int16(bitPattern: UInt16(truncatingIfNeeded: raw))) / scale
        default: return nil
        }
    }

    private static func bigEndian(_ bytes: [UInt8], count: Int) -> UInt32? {
        guard bytes.count >= count else { return nil }
        return bytes.prefix(count).reduce(UInt32(0)) { ($0 << 8) | UInt32($1) }
    }
}

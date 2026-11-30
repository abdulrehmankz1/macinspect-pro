import Foundation

/// One physical key on the on-screen MacBook keyboard; `keyCode` is the virtual key code (kVK_*).
struct KeyCap: Identifiable, Hashable, Sendable {
    enum Kind: Hashable, Sendable { case standard, modifier, function }

    let keyCode: UInt16
    let label: String
    let width: Double
    let kind: Kind

    var id: UInt16 { keyCode }
}

enum KeySlot: Identifiable, Hashable, Sendable {
    case key(KeyCap)
    /// Half-height up/down arrows sharing one key position.
    case stacked(KeyCap, KeyCap)
    case gap(id: String, width: Double)

    var id: String {
        switch self {
        case .key(let cap): "k\(cap.keyCode)"
        case .stacked(let top, let bottom): "s\(top.keyCode)-\(bottom.keyCode)"
        case .gap(let id, _): "g\(id)"
        }
    }

    var caps: [KeyCap] {
        switch self {
        case .key(let cap): [cap]
        case .stacked(let top, let bottom): [top, bottom]
        case .gap: []
        }
    }
}

enum KeyboardLayoutKind: String, CaseIterable, Identifiable, Sendable {
    case ansi, iso

    var id: String { rawValue }
    var title: String { self == .ansi ? "US (ANSI)" : "International (ISO)" }
}

enum MacKeyboardLayout {
    static let capsLockKeyCode: UInt16 = 57
    static let fnKeyCode: UInt16 = 63

    /// Device-dependent modifier bits (NX_DEVICE*KEYMASK) used to tell left from right modifiers.
    static let modifierMasks: [UInt16: UInt] = [
        56: 0x0000_0002, 60: 0x0000_0004,
        59: 0x0000_0001, 62: 0x0000_2000,
        58: 0x0000_0020, 61: 0x0000_0040,
        55: 0x0000_0008, 54: 0x0000_0010,
        63: 0x0080_0000
    ]

    static let functionRow: [KeyCap] = {
        let codes: [UInt16] = [122, 120, 99, 118, 96, 97, 98, 100, 101, 109, 103, 111]
        var row = [MacKeyboardLayout.key("esc", 53, 1.5, .function)]
        for (index, code) in codes.enumerated() {
            row.append(MacKeyboardLayout.key("F\(index + 1)", code, 1, .function))
        }
        return row
    }()

    static func mainRows(_ layout: KeyboardLayoutKind) -> [[KeySlot]] {
        let digits: [KeySlot] = zip(["1", "2", "3", "4", "5", "6", "7", "8", "9", "0", "-", "="],
                                    [18, 19, 20, 21, 23, 22, 26, 28, 25, 29, 27, 24] as [UInt16])
            .map { .key(key($0, $1)) }
        let top = letters("QWERTYUIOP[]", [12, 13, 14, 15, 17, 16, 32, 34, 31, 35, 33, 30])
        let home = letters("ASDFGHJKL;'", [0, 1, 2, 3, 5, 4, 38, 40, 37, 41, 39])
        let bottom = letters("ZXCVBNM,./", [6, 7, 8, 9, 11, 45, 46, 43, 47, 44])
        let backslash = KeySlot.key(key("\\", 42))
        let grave = KeySlot.key(key("`", 50))

        let numberRow: [KeySlot]
        let topRow: [KeySlot]
        let homeRow: [KeySlot]
        let shiftRow: [KeySlot]
        switch layout {
        case .ansi:
            numberRow = [grave] + digits + [.key(key("delete", 51, 1.5))]
            topRow = [.key(key("tab", 48, 1.5))] + top + [backslash]
            homeRow = [.key(key("caps lock", capsLockKeyCode, 1.75, .modifier))] + home + [.key(key("return", 36, 1.75))]
            shiftRow = [.key(key("shift", 56, 2.25, .modifier))] + bottom + [.key(key("shift", 60, 2.25, .modifier))]
        case .iso:
            numberRow = [.key(key("§", 10))] + digits + [.key(key("delete", 51, 1.5))]
            topRow = [.key(key("tab", 48, 1.5))] + top + [.key(key("return", 36))]
            homeRow = [.key(key("caps lock", capsLockKeyCode, 1.75, .modifier))] + home + [backslash, .gap(id: "iso-return", width: 0.75)]
            shiftRow = [.key(key("shift", 56, 1.25, .modifier)), grave] + bottom + [.key(key("shift", 60, 2.25, .modifier))]
        }
        let modifierRow: [KeySlot] = [
            .key(key("fn", fnKeyCode, 1, .modifier)),
            .key(key("control", 59, 1, .modifier)),
            .key(key("option", 58, 1, .modifier)),
            .key(key("command", 55, 1.25, .modifier)),
            .key(key("space", 49, 5)),
            .key(key("command", 54, 1.25, .modifier)),
            .key(key("option", 61, 1, .modifier)),
            .key(key("←", 123)),
            .stacked(key("↑", 126), key("↓", 125)),
            .key(key("→", 124))
        ]
        return [numberRow, topRow, homeRow, shiftRow, modifierRow]
    }

    static func allMainCaps(_ layout: KeyboardLayoutKind) -> [KeyCap] {
        mainRows(layout).flatMap { $0.flatMap(\.caps) }
    }

    static func label(for keyCode: UInt16, layout: KeyboardLayoutKind) -> String {
        if let cap = (allMainCaps(layout) + functionRow).first(where: { $0.keyCode == keyCode }) {
            switch keyCode {
            case 56, 59, 58, 55: return "left \(cap.label)"
            case 60, 62, 61, 54: return "right \(cap.label)"
            default: return cap.label.count == 1 ? cap.label.uppercased() : cap.label
            }
        }
        return "key \(keyCode)"
    }

    private static func key(_ label: String, _ code: UInt16, _ width: Double = 1, _ kind: KeyCap.Kind = .standard) -> KeyCap {
        KeyCap(keyCode: code, label: label, width: width, kind: kind)
    }

    private static func letters(_ characters: String, _ codes: [UInt16]) -> [KeySlot] {
        zip(characters.map(String.init), codes).map { .key(key($0, $1)) }
    }
}

import Foundation

public struct ModifierSet: OptionSet, Codable, Hashable, Sendable {
    public let rawValue: Int
    public init(rawValue: Int) { self.rawValue = rawValue }
    public static let command = ModifierSet(rawValue: 1 << 0)
    public static let shift   = ModifierSet(rawValue: 1 << 1)
    public static let option  = ModifierSet(rawValue: 1 << 2)
    public static let control = ModifierSet(rawValue: 1 << 3)
}

public struct Hotkey: Codable, Equatable, Hashable, Sendable {
    public var keyCode: UInt32
    public var modifiers: ModifierSet

    public init(keyCode: UInt32, modifiers: ModifierSet) {
        self.keyCode = keyCode
        self.modifiers = modifiers
    }

    /// e.g. "⇧⌘2" — modifiers in macOS order ⌃⌥⇧⌘.
    public var displayString: String {
        var s = ""
        if modifiers.contains(.control) { s += "⌃" }
        if modifiers.contains(.option) { s += "⌥" }
        if modifiers.contains(.shift) { s += "⇧" }
        if modifiers.contains(.command) { s += "⌘" }
        return s + keyName
    }

    public var keyName: String { KeyNames.name(for: keyCode) }

    /// Carbon modifier mask (cmdKey=256, shiftKey=512, optionKey=2048, controlKey=4096).
    public var carbonModifiers: UInt32 {
        var m: UInt32 = 0
        if modifiers.contains(.command) { m |= 256 }
        if modifiers.contains(.shift) { m |= 512 }
        if modifiers.contains(.option) { m |= 2048 }
        if modifiers.contains(.control) { m |= 4096 }
        return m
    }

    /// Plain ⌘ + an everyday editing key (C, V, X, S, Z, A, Q, W, N, O, P, F). Registering one globally would break it in every app.
    public var isCommonEditingShortcut: Bool {
        modifiers == [.command] && [8, 9, 7, 1, 6, 0, 12, 13, 45, 31, 35, 3].contains(keyCode)
    }

    /// ⇧⌘3, ⇧⌘4, ⇧⌘5 (and their ⌃ variants) belong to macOS's own screenshot tool.
    public var isReservedBySystem: Bool {
        let base = modifiers.subtracting(.control)
        return base == [.shift, .command] && [20, 21, 23].contains(keyCode)
    }
}

/// Key names for ANSI virtual key codes (kVK_*).
public enum KeyNames {
    static let table: [UInt32: String] = [
        0: "A", 1: "S", 2: "D", 3: "F", 4: "H", 5: "G", 6: "Z", 7: "X", 8: "C", 9: "V",
        11: "B", 12: "Q", 13: "W", 14: "E", 15: "R", 16: "Y", 17: "T",
        18: "1", 19: "2", 20: "3", 21: "4", 22: "6", 23: "5", 24: "=", 25: "9", 26: "7",
        27: "-", 28: "8", 29: "0", 30: "]", 31: "O", 32: "U", 33: "[", 34: "I", 35: "P",
        36: "↩", 37: "L", 38: "J", 39: "'", 40: "K", 41: ";", 42: "\\", 43: ",", 44: "/",
        45: "N", 46: "M", 47: ".", 48: "⇥", 49: "Space", 50: "`", 51: "⌫", 53: "⎋",
        96: "F5", 97: "F6", 98: "F7", 99: "F3", 100: "F8", 101: "F9", 103: "F11",
        105: "F13", 107: "F14", 109: "F10", 111: "F12", 113: "F15", 118: "F4",
        120: "F2", 122: "F1", 123: "←", 124: "→", 125: "↓", 126: "↑",
    ]
    public static func name(for keyCode: UInt32) -> String { table[keyCode] ?? "Key\(keyCode)" }

    /// The character to use as an NSMenuItem keyEquivalent, if the key has one.
    public static func menuKeyEquivalent(for keyCode: UInt32) -> String? {
        guard let n = table[keyCode], n.count == 1, n.unicodeScalars.first!.isASCII else { return nil }
        return n.lowercased()
    }
}

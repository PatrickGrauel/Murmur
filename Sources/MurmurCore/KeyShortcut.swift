import Foundation

/// A key pressed together with modifier keys, where the left and right ones count as different.
public struct KeyShortcut: Codable, Equatable, Sendable {
    /// The bits macOS sets in a key event's flags for each physical modifier key.
    public struct Modifiers: OptionSet, Codable, Hashable, Sendable {
        public let rawValue: UInt64
        public init(rawValue: UInt64) { self.rawValue = rawValue }

        public static let leftControl = Modifiers(rawValue: 0x1)
        public static let leftShift = Modifiers(rawValue: 0x2)
        public static let rightShift = Modifiers(rawValue: 0x4)
        public static let leftCommand = Modifiers(rawValue: 0x8)
        public static let rightCommand = Modifiers(rawValue: 0x10)
        public static let leftOption = Modifiers(rawValue: 0x20)
        public static let rightOption = Modifiers(rawValue: 0x40)
        public static let rightControl = Modifiers(rawValue: 0x2000)

        /// In the order macOS shows them.
        fileprivate static let names: [(Modifiers, String)] = [
            (.leftControl, "Left ⌃"), (.rightControl, "Right ⌃"), (.leftOption, "Left ⌥"), (.rightOption, "Right ⌥"),
            (.leftShift, "Left ⇧"), (.rightShift, "Right ⇧"), (.leftCommand, "Left ⌘"), (.rightCommand, "Right ⌘"),
        ]
        private static let all = Modifiers(names.map(\.0))

        /// Keeps only the modifier keys from an event's flags.
        public init(eventFlags: UInt64) { self = Modifiers(rawValue: eventFlags).intersection(.all) }
    }

    /// The key's position, which is the same whatever the keyboard layout.
    public let keyCode: UInt16
    public let modifiers: Modifiers
    /// What the key typed when the shortcut was chosen, for showing it.
    public let key: String

    public init(keyCode: UInt16, modifiers: Modifiers, key: String) {
        self.keyCode = keyCode
        self.modifiers = modifiers
        self.key = key
    }

    /// Makes a shortcut from a key press. Nil without Command, Control or Option, because the key would
    /// no longer type anything, and for keys that have no character to show.
    public init?(keyCode: UInt16, eventFlags: UInt64, characters: String?) {
        let modifiers = Modifiers(eventFlags: eventFlags)
        guard !modifiers.subtracting([.leftShift, .rightShift]).isEmpty,
              let character = characters?.uppercased().first else { return nil }
        let key = character == " " ? "Space" : String(character)
        // Arrows and function keys report private characters; Return, Tab and the like are control characters.
        guard key == "Space" || character.isLetter || character.isNumber || character.isPunctuation || character.isSymbol
        else { return nil }
        self.init(keyCode: keyCode, modifiers: modifiers, key: key)
    }

    /// "Left ⌘ D"
    public var label: String {
        (Modifiers.names.filter { modifiers.contains($0.0) }.map(\.1) + [key]).joined(separator: " ")
    }

    public func matches(keyCode: UInt16, eventFlags: UInt64) -> Bool {
        keyCode == self.keyCode && Modifiers(eventFlags: eventFlags) == modifiers
    }

    /// Whether both would react to the same key press.
    public func isSameKeys(as other: KeyShortcut) -> Bool { keyCode == other.keyCode && modifiers == other.modifiers }
}

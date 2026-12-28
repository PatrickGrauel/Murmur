import Foundation
import Testing
@testable import MurmurCore

struct KeyShortcutTests {
    // Real events also carry the side-independent Command bit and an unrelated one.
    private let leftCommand: UInt64 = 0x10_0108
    private let rightCommand: UInt64 = 0x10_0110
    private let shortcut = KeyShortcut(keyCode: 1, modifiers: .leftCommand, key: "S")

    @Test func tellsLeftFromRight() {
        #expect(shortcut.matches(keyCode: 1, eventFlags: leftCommand))
        #expect(!shortcut.matches(keyCode: 1, eventFlags: rightCommand))
        #expect(!shortcut.matches(keyCode: 1, eventFlags: leftCommand | rightCommand))
    }

    @Test func needsExactlyTheSameKeys() {
        #expect(!shortcut.matches(keyCode: 2, eventFlags: leftCommand))
        #expect(!shortcut.matches(keyCode: 1, eventFlags: 0))
        // Left Shift too, as in Save As.
        #expect(!shortcut.matches(keyCode: 1, eventFlags: leftCommand | 0x2_0002))
        // Caps Lock doesn't matter.
        #expect(shortcut.matches(keyCode: 1, eventFlags: leftCommand | 0x1_0000))
    }

    @Test func recordsAKeyPress() {
        #expect(KeyShortcut(keyCode: 1, eventFlags: leftCommand, characters: "s") == shortcut)
        #expect(shortcut.label == "Left ⌘ S")
        #expect(KeyShortcut(keyCode: 49, eventFlags: 0x2001 | 0x40, characters: " ")?.label == "Left ⌃ Right ⌃ Right ⌥ Space")
    }

    @Test func refusesKeysThatShouldKeepTyping() {
        #expect(KeyShortcut(keyCode: 1, eventFlags: 0, characters: "s") == nil)
        #expect(KeyShortcut(keyCode: 1, eventFlags: 0x2, characters: "S") == nil)
        #expect(KeyShortcut(keyCode: 36, eventFlags: leftCommand, characters: "\r") == nil)
        #expect(KeyShortcut(keyCode: 126, eventFlags: leftCommand, characters: "\u{F700}") == nil)
        #expect(KeyShortcut(keyCode: 1, eventFlags: leftCommand, characters: nil) == nil)
    }

    @Test func survivesSaving() throws {
        let data = try JSONEncoder().encode(["image": shortcut])
        #expect(try JSONDecoder().decode([String: KeyShortcut].self, from: data) == ["image": shortcut])
    }
}

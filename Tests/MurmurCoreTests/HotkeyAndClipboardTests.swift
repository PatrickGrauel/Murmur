import AppKit
import Testing
@testable import MurmurCore

struct HotkeyTrackerTests {
    @Test func holdAndRelease() {
        var tracker = HotkeyTracker()
        #expect(tracker.rightOption(isDown: true, otherModifiersDown: false) == .start)
        #expect(tracker.rightOption(isDown: false, otherModifiersDown: false) == .stop)
        #expect(tracker.rightOption(isDown: true, otherModifiersDown: false) == .start)
    }

    @Test func anotherKeyCancelsOnce() {
        var tracker = HotkeyTracker()
        _ = tracker.rightOption(isDown: true, otherModifiersDown: false)
        #expect(tracker.otherKey() == .cancel)
        #expect(tracker.otherKey() == .none)
        #expect(tracker.rightOption(isDown: false, otherModifiersDown: false) == .none)
        #expect(tracker.rightOption(isDown: true, otherModifiersDown: false) == .start)
    }

    @Test func shortcutsStartedWithAnotherModifierAreIgnored() {
        var tracker = HotkeyTracker()
        #expect(tracker.otherKey() == .none)
        #expect(tracker.rightOption(isDown: true, otherModifiersDown: true) == .none)
        #expect(tracker.rightOption(isDown: false, otherModifiersDown: true) == .none)
    }
}

struct ClipboardTests {
    @Test func previousContentsComeBack() {
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        let item = NSPasteboardItem()
        item.setString("before", forType: .string)
        item.setData(Data("{\\rtf1 before}".utf8), forType: .rtf)
        board.clearContents()
        board.writeObjects([item])

        let snapshot = ClipboardSnapshot(of: board)
        ClipboardSnapshot.writeTemporary("dictated", to: board)
        #expect(board.string(forType: .string) == "dictated")
        snapshot.restore(to: board)
        #expect(board.string(forType: .string) == "before")
        #expect(board.data(forType: .rtf) == Data("{\\rtf1 before}".utf8))
    }

    @Test func emptyClipboardStaysEmpty() {
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        board.clearContents()
        let snapshot = ClipboardSnapshot(of: board)
        ClipboardSnapshot.writeTemporary("dictated", to: board)
        snapshot.restore(to: board)
        #expect(board.string(forType: .string) == nil)
    }
}

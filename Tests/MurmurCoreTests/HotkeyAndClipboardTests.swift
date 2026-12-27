import AppKit
import Testing
@testable import MurmurCore

struct HotkeyTrackerTests {
    private func press(_ tracker: inout HotkeyTracker, _ time: Double, others: Bool = false) -> HotkeyTracker.Action {
        tracker.fn(isDown: true, otherModifiersDown: others, at: time)
    }

    private func release(_ tracker: inout HotkeyTracker, _ time: Double) -> HotkeyTracker.Action {
        tracker.fn(isDown: false, otherModifiersDown: false, at: time)
    }

    @Test func holdAndRelease() {
        var tracker = HotkeyTracker()
        #expect(press(&tracker, 0) == .start)
        #expect(release(&tracker, 2) == .stop)
        #expect(press(&tracker, 2.1) == .start)
    }

    @Test func doubleTapRecordsUntilTheNextPress() {
        var tracker = HotkeyTracker()
        #expect(press(&tracker, 0) == .start)
        #expect(release(&tracker, 0.1) == .none)
        #expect(tracker.isWaitingForSecondTap)
        #expect(press(&tracker, 0.25) == .lock)
        #expect(release(&tracker, 0.35) == .none)
        // The timer from the first tap must not end it, and neither must typing.
        #expect(tracker.secondTapDidNotCome() == .none)
        #expect(tracker.otherKey() == .none)
        #expect(tracker.isLocked)
        #expect(press(&tracker, 60) == .stop)
        #expect(release(&tracker, 60.1) == .none)
        #expect(press(&tracker, 61) == .start)
    }

    @Test func singleTapIsDiscarded() {
        var tracker = HotkeyTracker()
        _ = press(&tracker, 0)
        _ = release(&tracker, 0.1)
        #expect(tracker.secondTapDidNotCome() == .cancel)
        #expect(press(&tracker, 1) == .start)
    }

    @Test func escapeCancelsHandsFree() {
        var tracker = HotkeyTracker()
        _ = press(&tracker, 0)
        _ = release(&tracker, 0.1)
        _ = press(&tracker, 0.2)
        #expect(tracker.otherKey(isEscape: true) == .cancel)
        #expect(release(&tracker, 0.3) == .none)
        #expect(press(&tracker, 1) == .start)
    }

    @Test func anotherKeyWhileHoldingCancelsOnce() {
        var tracker = HotkeyTracker()
        _ = press(&tracker, 0)
        #expect(tracker.otherKey() == .cancel)
        #expect(tracker.otherKey() == .none)
        #expect(release(&tracker, 1) == .none)
        #expect(press(&tracker, 2) == .start)
    }

    @Test func shortcutsStartedWithAnotherModifierAreIgnored() {
        var tracker = HotkeyTracker()
        #expect(press(&tracker, 0, others: true) == .none)
        #expect(release(&tracker, 1) == .none)
        #expect(press(&tracker, 2) == .start)
    }
}

/// On the main thread like the app, because NSPasteboard isn't thread-safe.
@MainActor struct ClipboardTests {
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

import AppKit
import Carbon.HIToolbox
import MurmurCore

/// Watches the fn key system-wide. It only observes, so key presses still reach the app in front.
@MainActor
final class HotkeyMonitor {
    /// Marks Murmur's own Cmd+V so it isn't mistaken for the user pressing a key.
    static let syntheticEventTag: Int64 = 0x4D75726D

    var onAction: ((HotkeyTracker.Action) -> Void)?

    /// Whether a recording is really running. It can also end by itself, at the time limit.
    var isRecording: () -> Bool = { false }

    private var tracker = HotkeyTracker()
    private var monitors: [Any] = []

    /// Global monitoring only delivers keys if Accessibility was already granted, so call this again after that.
    func start() {
        monitors.forEach(NSEvent.removeMonitor)
        let events: NSEvent.EventTypeMask = [.flagsChanged, .keyDown]
        monitors = [
            NSEvent.addGlobalMonitorForEvents(matching: events) { [weak self] event in
                MainActor.assumeIsolated { self?.handle(event) }
            },
            NSEvent.addLocalMonitorForEvents(matching: events) { [weak self] event in
                MainActor.assumeIsolated { self?.handle(event) }
                return event
            },
        ].compactMap { $0 }
    }

    /// Tells the monitor about a shortcut that macOS delivered elsewhere, so a held
    /// recording is cancelled.
    func noteShortcut() {
        let action = tracker.otherKey()
        if action != .none { onAction?(action) }
    }

    private func handle(_ event: NSEvent) {
        if event.cgEvent?.getIntegerValueField(.eventSourceUserData) == Self.syntheticEventTag { return }

        let action: HotkeyTracker.Action
        if event.type == .flagsChanged, event.keyCode == kVK_Function {
            let isDown = event.modifierFlags.contains(.function)
            if isDown, tracker.isLocked, !isRecording() { tracker = HotkeyTracker() }
            action = tracker.fn(
                isDown: isDown,
                otherModifiersDown: !event.modifierFlags.isDisjoint(with: [.shift, .control, .option, .command]),
                at: event.timestamp)
            if tracker.isWaitingForSecondTap { giveUpOnSecondTap() }
        } else {
            action = tracker.otherKey(isEscape: event.type == .keyDown && event.keyCode == kVK_Escape)
        }
        if action != .none { onAction?(action) }
    }

    private func giveUpOnSecondTap() {
        Task {
            try? await Task.sleep(for: .seconds(HotkeyTracker.doubleTapTime))
            let action = tracker.secondTapDidNotCome()
            if action != .none { onAction?(action) }
        }
    }
}

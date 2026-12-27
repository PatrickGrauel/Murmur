import AppKit
import MurmurCore

/// Watches Right Option system-wide. It only observes, so key presses still reach the app in front.
@MainActor
final class HotkeyMonitor {
    /// Marks Murmur's own Cmd+V so it isn't mistaken for the user pressing a key.
    static let syntheticEventTag: Int64 = 0x4D75726D

    var onAction: ((HotkeyTracker.Action) -> Void)?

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

    private func handle(_ event: NSEvent) {
        if event.cgEvent?.getIntegerValueField(.eventSourceUserData) == Self.syntheticEventTag { return }

        let action: HotkeyTracker.Action
        if event.type == .flagsChanged, event.keyCode == 61 {
            // Device-dependent bits tell the two Option keys apart: 0x20 is left, 0x40 is right.
            let flags = event.modifierFlags
            action = tracker.rightOption(
                isDown: flags.rawValue & 0x40 != 0,
                otherModifiersDown: flags.rawValue & 0x20 != 0
                    || !flags.isDisjoint(with: [.shift, .control, .command]))
        } else {
            action = tracker.otherKey()
        }
        if action != .none { onAction?(action) }
    }
}

import AppKit
import MurmurCore
import Synchronization

/// Notices the capture shortcuts system-wide and keeps them from the app in front. Unlike the
/// shortcuts in `ShortcutCenter`, it can tell the left modifier keys from the right ones.
/// Needs the Accessibility permission.
@MainActor
final class CaptureKeyTap {
    var onPress: ((CaptureKind) -> Void)?

    private let filter = Filter()

    func start() {
        filter.start { [weak self] kind in
            Task { @MainActor in self?.onPress?(kind) }
        }
    }

    /// Keeps the shortcuts in step with the settings.
    func follow(_ settings: Settings) {
        withObservationTracking {
            // While a new shortcut is being chosen, every key has to reach the settings window.
            filter.use(settings.isChoosingShortcut ? [:] : settings.captureShortcuts)
        } onChange: { [weak self] in
            Task { @MainActor in self?.follow(settings) }
        }
    }
}

/// Every key press on the Mac waits for this, so it runs on a thread of its own that is never busy.
private final class Filter: Sendable {
    private struct State {
        var shortcuts: [CaptureKind: KeyShortcut] = [:]
        /// Keys whose press was kept from the app, so the release is too.
        var held: Set<UInt16> = []
        var onPress: (@Sendable (CaptureKind) -> Void)?
        nonisolated(unsafe) var tap: CFMachPort?
    }

    private let state = Mutex(State())

    func use(_ shortcuts: [CaptureKind: KeyShortcut]) { state.withLock { $0.shortcuts = shortcuts } }

    /// Does nothing if it's already running. Without the permission it fails, so call it again after that.
    func start(onPress: @escaping @Sendable (CaptureKind) -> Void) {
        guard state.withLock({ $0.tap == nil }) else { return }
        let events = CGEventMask(1 << CGEventType.keyDown.rawValue | 1 << CGEventType.keyUp.rawValue)
        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap, eventsOfInterest: events,
            callback: { _, type, event, context in
                let filter = Unmanaged<Filter>.fromOpaque(context!).takeUnretainedValue()
                return filter.keeps(type, event) ? nil : Unmanaged.passUnretained(event)
            },
            // Lives as long as the app.
            userInfo: Unmanaged.passRetained(self).toOpaque())
        else { return }
        state.withLock {
            $0.onPress = onPress
            $0.tap = tap
        }
        let thread = Thread { [self] in
            guard let tap = state.withLock({ $0.tap }) else { return }
            CFRunLoopAddSource(CFRunLoopGetCurrent(), CFMachPortCreateRunLoopSource(nil, tap, 0), .commonModes)
            CFRunLoopRun()
        }
        thread.name = "Capture shortcuts"
        thread.qualityOfService = .userInteractive
        thread.start()
    }

    /// Whether the app in front shouldn't get this event.
    private func keeps(_ type: CGEventType, _ event: CGEvent) -> Bool {
        state.withLock { state in
            let key = UInt16(event.getIntegerValueField(.keyboardEventKeycode))
            switch type {
            case .tapDisabledByTimeout, .tapDisabledByUserInput:
                state.held = []
                if let tap = state.tap { CGEvent.tapEnable(tap: tap, enable: true) }
                return false
            case .keyUp: return state.held.remove(key) != nil
            case .keyDown:
                // A held key repeats.
                if event.getIntegerValueField(.keyboardEventAutorepeat) != 0 { return state.held.contains(key) }
                guard let kind = state.shortcuts.first(where: {
                    $0.value.matches(keyCode: key, eventFlags: event.flags.rawValue)
                })?.key else { return false }
                state.held.insert(key)
                state.onPress?(kind)
                return true
            default: return false
            }
        }
    }
}

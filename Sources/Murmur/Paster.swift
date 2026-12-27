import AppKit
import MurmurCore

@MainActor
enum Paster {
    /// Pastes into `app` and puts the previous clipboard back.
    /// Returns false if the app couldn't be brought to the front; then the text stays on the clipboard.
    static func paste(_ text: String, into app: NSRunningApplication?) async -> Bool {
        let pasteboard = NSPasteboard.general
        guard Permissions.accessibility, let app, await bringToFront(app) else {
            ClipboardSnapshot.writeTemporary(text, to: pasteboard)
            return false
        }

        let previous = ClipboardSnapshot(of: pasteboard)
        ClipboardSnapshot.writeTemporary(text, to: pasteboard)
        let ours = pasteboard.changeCount
        pressCommandV()

        // The app reads the clipboard at its own pace, and nothing reports when it's done.
        try? await Task.sleep(for: .milliseconds(700))
        // Leave the clipboard alone if something new was copied in the meantime.
        if pasteboard.changeCount == ours { previous.restore(to: pasteboard) }
        return true
    }

    private static func bringToFront(_ app: NSRunningApplication) async -> Bool {
        func isInFront() -> Bool {
            NSWorkspace.shared.frontmostApplication?.processIdentifier == app.processIdentifier
        }
        if isInFront() { return true }
        if app.isTerminated { return false }

        // macOS ignores activation requests from background apps, but honours this Accessibility one.
        let element = AXUIElementCreateApplication(app.processIdentifier)
        AXUIElementSetAttributeValue(element, kAXFrontmostAttribute as CFString, kCFBooleanTrue)
        for _ in 0..<20 {
            try? await Task.sleep(for: .milliseconds(50))
            if isInFront() {
                // Give the window a moment to take keyboard focus.
                try? await Task.sleep(for: .milliseconds(100))
                return true
            }
        }
        return false
    }

    private static func pressCommandV() {
        let source = CGEventSource(stateID: .privateState)
        for isDown in [true, false] {
            // Key code 9 is V on both US and German keyboards.
            let event = CGEvent(keyboardEventSource: source, virtualKey: 9, keyDown: isDown)
            event?.flags = .maskCommand
            event?.setIntegerValueField(.eventSourceUserData, value: HotkeyMonitor.syntheticEventTag)
            event?.post(tap: .cgSessionEventTap)
        }
    }
}

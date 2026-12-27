import AppKit
import MurmurCore

@MainActor
enum Paster {
    /// Pastes into `app` and puts the previous clipboard back.
    /// Returns false if the app couldn't be brought to the front; then the text stays on the clipboard.
    /// - Parameter onPasted: Called as soon as the text is in, before the clipboard is put back.
    static func paste(_ text: String, into app: NSRunningApplication?, onPasted: () -> Void) async -> Bool {
        let pasteboard = NSPasteboard.general
        guard Permissions.accessibility, let app, await bringToFront(app) else {
            ClipboardSnapshot.writeTemporary(text, to: pasteboard)
            return false
        }

        let previous = ClipboardSnapshot(of: pasteboard)
        ClipboardSnapshot.writeTemporary(text, to: pasteboard)
        let ours = pasteboard.changeCount
        press(KeyCode.v)
        onPasted()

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

    /// Reads the selected text by copying it, then puts the clipboard back. Nil if nothing is selected.
    static func copySelection() async -> String? {
        // The shortcut's own Option key would turn Cmd+C into something else.
        for _ in 0..<40 where CGEventSource.flagsState(.combinedSessionState).contains(.maskAlternate) {
            try? await Task.sleep(for: .milliseconds(50))
        }
        let pasteboard = NSPasteboard.general
        let previous = ClipboardSnapshot(of: pasteboard)
        let before = pasteboard.changeCount
        press(KeyCode.c)
        for _ in 0..<25 where pasteboard.changeCount == before {
            try? await Task.sleep(for: .milliseconds(20))
        }
        guard pasteboard.changeCount != before else { return nil }
        // Some apps clear the clipboard first and fill it a moment later.
        try? await Task.sleep(for: .milliseconds(40))
        let text = pasteboard.string(forType: .string)
        previous.restore(to: pasteboard)
        return text?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false ? text : nil
    }

    /// Positions that are the same on US and German keyboards.
    private enum KeyCode {
        static let c: CGKeyCode = 8
        static let v: CGKeyCode = 9
    }

    /// Presses Cmd and a key.
    private static func press(_ key: CGKeyCode) {
        let source = CGEventSource(stateID: .privateState)
        for isDown in [true, false] {
            let event = CGEvent(keyboardEventSource: source, virtualKey: key, keyDown: isDown)
            event?.flags = .maskCommand
            event?.setIntegerValueField(.eventSourceUserData, value: HotkeyMonitor.syntheticEventTag)
            event?.post(tap: .cgSessionEventTap)
        }
    }
}

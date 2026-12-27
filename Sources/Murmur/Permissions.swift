import AppKit
import AVFoundation

enum Permissions {
    static var microphone: Bool { AVCaptureDevice.authorizationStatus(for: .audio) == .authorized }

    /// Needed to notice Right Option in other apps and to press Cmd+V there.
    static var accessibility: Bool { AXIsProcessTrusted() }

    /// Shows the system prompts for anything not decided yet.
    static func request() {
        if AVCaptureDevice.authorizationStatus(for: .audio) == .notDetermined {
            AVCaptureDevice.requestAccess(for: .audio) { _ in }
        }
        // The value of kAXTrustedCheckOptionPrompt, which Swift 6 can't import safely.
        if !accessibility { AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary) }
    }

    static func openSettings(_ pane: String) {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?\(pane)")!)
    }
}

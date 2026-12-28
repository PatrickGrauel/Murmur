import AppKit
import AVFoundation

enum Permissions {
    static var microphone: Bool { AVCaptureDevice.authorizationStatus(for: .audio) == .authorized }

    /// Needed to notice fn in other apps and to press Cmd+V there.
    static var accessibility: Bool { AXIsProcessTrusted() }

    /// Needed only for screen captures, so it isn't part of `allGranted`.
    static var screenRecording: Bool { CGPreflightScreenCaptureAccess() }

    static func requestScreenRecording() { CGRequestScreenCaptureAccess() }

    static var allGranted: Bool { microphone && accessibility }

    /// Shows the system prompts for anything not decided yet.
    static func request() {
        requestMicrophone()
        if !accessibility { promptForAccessibility() }
    }

    /// macOS asks only once. After that, only System Settings can change the answer.
    static func requestMicrophone() {
        if AVCaptureDevice.authorizationStatus(for: .audio) == .notDetermined {
            AVCaptureDevice.requestAccess(for: .audio) { _ in }
        }
    }

    /// Asks, or opens System Settings if macOS won't ask again.
    static func askForMicrophone() {
        if AVCaptureDevice.authorizationStatus(for: .audio) == .notDetermined {
            requestMicrophone()
        } else {
            openSettings("Privacy_Microphone")
        }
    }

    /// Asks first, which also puts Murmur in the list in System Settings, and opens that list from then on.
    @MainActor static func askForAccessibility() {
        if hasPrompted { return openSettings("Privacy_Accessibility") }
        hasPrompted = true
        promptForAccessibility()
    }

    @MainActor private static var hasPrompted = false

    private static func promptForAccessibility() {
        // The value of kAXTrustedCheckOptionPrompt, which Swift 6 can't import safely.
        AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary)
    }

    static func openSettings(_ pane: String) {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?\(pane)")!)
    }

    /// Whether pressing fn also opens the emoji picker, switches the input source or starts Apple's dictation.
    static var fnHasSystemAction: Bool {
        CFPreferencesAppSynchronize("com.apple.HIToolbox" as CFString)
        return CFPreferencesCopyAppValue("AppleFnUsageType" as CFString, "com.apple.HIToolbox" as CFString) as? Int != 0
    }

    static func openKeyboardSettings() {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.Keyboard-Settings.extension")!)
    }
}

import AppKit
import MurmurCore

/// Reads the text field a dictation was pasted into, for up to a minute, and reports words the user corrects there.
@MainActor
final class FixWatcher {
    private var task: Task<Void, Never>?
    /// What was dictated into the field in use, so earlier dictations can still be corrected.
    private var recent: (field: FocusedField, texts: [String])?

    func stop() {
        task?.cancel()
        recent = nil
    }

    func watch(_ text: String, in app: NSRunningApplication, language: Language, dictionary: [DictionaryEntry],
               declined: Set<String>, onFix: @escaping (Fix) -> Void) {
        let previous = task
        previous?.cancel()
        let pid = app.processIdentifier
        let isElectron = app.bundleURL.map {
            FileManager.default.fileExists(atPath: $0.appending(path: "Contents/Frameworks/Electron Framework.framework").path)
        } ?? false
        task = Task {
            // Lets the previous watch hand over a correction it was still waiting on.
            await previous?.value
            // Electron apps only describe their text fields once asked to.
            if isElectron { await FocusedField.enable(in: pid) }
            guard let (field, watch) = await start(text, in: pid, language: language, dictionary: dictionary, declined: declined)
            else { return }
            await follow(field, watch, onFix: onFix)
        }
    }

    /// Waits for the pasted text to show up in the field.
    private func start(_ text: String, in pid: pid_t, language: Language, dictionary: [DictionaryEntry],
                       declined: Set<String>) async -> (FocusedField, FixWatch)? {
        for _ in 0..<10 {
            guard (try? await Task.sleep(for: .milliseconds(300))) != nil else { return nil }
            guard let field = await FocusedField.focused(in: pid), let content = await field.text() else { continue }
            var texts = [text]
            if let recent, recent.field == field { texts = recent.texts.suffix(9) + texts }
            let watch = FixWatch(field: content, dictated: texts, dictionary: dictionary, declined: declined) {
                Self.isKnown($0, in: language)
            }
            guard let watch else { continue }
            recent = (field, texts)
            return (field, watch)
        }
        return nil
    }

    private func follow(_ field: FocusedField, _ watch: FixWatch, onFix: (Fix) -> Void) async {
        var watch = watch
        let start = ProcessInfo.processInfo.systemUptime
        while true {
            let isCancelled = (try? await Task.sleep(for: .milliseconds(500))) == nil
            let time = ProcessInfo.processInfo.systemUptime
            guard !isCancelled, time - start < 60, let text = await field.text() else { break }
            if let fix = watch.see(text, at: time) { onFix(fix) }
        }
        if let fix = watch.end() { onFix(fix) }
    }

    private static func isKnown(_ word: String, in language: Language) -> Bool {
        let checker = NSSpellChecker.shared
        // Without a dictionary for the language, only capitals can tell a name.
        guard checker.availableLanguages.contains(where: { $0.hasPrefix(language.code) }) else { return true }
        return checker.checkSpelling(of: word, startingAt: 0, language: language.code, wrap: false,
                                     inSpellDocumentWithTag: 0, wordCount: nil).length == 0
    }
}

/// A text field in another app. Reading waits for that app, so it never happens on the main thread.
struct FocusedField: @unchecked Sendable, Equatable {
    // Accessibility elements are immutable references and safe to use from any thread.
    private let element: AXUIElement

    /// Long documents would take too long to read over and over.
    private static let maximumLength = 20_000

    static func == (a: FocusedField, b: FocusedField) -> Bool { CFEqual(a.element, b.element) }

    @concurrent static func enable(in pid: pid_t) async {
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 0.5)
        AXUIElementSetAttributeValue(app, "AXManualAccessibility" as CFString, kCFBooleanTrue)
    }

    @concurrent static func focused(in pid: pid_t) async -> FocusedField? {
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 0.5)
        guard let value = copy(kAXFocusedUIElementAttribute, of: app), CFGetTypeID(value) == AXUIElementGetTypeID() else { return nil }
        let element = value as! AXUIElement
        AXUIElementSetMessagingTimeout(element, 0.5)
        return FocusedField(element: element)
    }

    /// Nil for password fields, long texts, and anything that isn't text or is gone.
    @concurrent func text() async -> String? {
        guard let role = Self.copy(kAXRoleAttribute, of: element) as? String,
              [kAXTextFieldRole, kAXTextAreaRole, kAXComboBoxRole].contains(role),
              Self.copy(kAXSubroleAttribute, of: element) as? String != kAXSecureTextFieldSubrole else { return nil }
        if let length = Self.copy(kAXNumberOfCharactersAttribute, of: element) as? Int, length > Self.maximumLength { return nil }
        guard let text = Self.copy(kAXValueAttribute, of: element) as? String, text.utf16.count <= Self.maximumLength else { return nil }
        return text
    }

    private static func copy(_ attribute: String, of element: AXUIElement) -> CFTypeRef? {
        var value: CFTypeRef?
        return AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success ? value : nil
    }
}

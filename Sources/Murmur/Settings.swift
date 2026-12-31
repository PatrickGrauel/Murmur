import AppKit
import MurmurCore

/// Everything that survives a restart. The API keys are separate, in the Keychain.
@MainActor @Observable
final class Settings {
    enum SetupProgress: String { case started, finished }
    /// Nil until the first-run setup has been shown.
    var setup: SetupProgress? = stored("setup") {
        didSet { UserDefaults.standard.set(setup?.rawValue, forKey: "setup") }
    }

    var language = stored("language") ?? Language.english { didSet { store(language, "language") } }
    /// The languages offered in the panel.
    private(set) var languages: [Language] = decoded("languages") ?? [.english, .german] { didSet { encode(languages, "languages") } }
    var polish = UserDefaults.standard.object(forKey: "polish") as? Bool ?? true {
        didSet { UserDefaults.standard.set(polish, forKey: "polish") }
    }
    /// The user's own cleanup prompt. Nil while the default is used.
    private(set) var cleanupPrompt = UserDefaults.standard.string(forKey: "cleanupPrompt") {
        didSet { UserDefaults.standard.set(cleanupPrompt, forKey: "cleanupPrompt") }
    }
    var model = stored("model") ?? TextModel.haiku { didSet { store(model, "model") } }

    /// What turns speech into text. OpenAI is opt-in: it costs money and gets the recordings.
    var speech = stored("speech") ?? SpeechEngine.apple { didSet { store(speech, "speech") } }

    var theme = stored("theme") ?? Theme.auto { didSet { store(theme, "theme") } }

    /// Whether the pill follows a recording at the bottom of the screen. Problems show there either way.
    var showsPill = UserDefaults.standard.object(forKey: "showsPill") as? Bool ?? true {
        didSet { UserDefaults.standard.set(showsPill, forKey: "showsPill") }
    }

    /// A capture without a shortcut is turned off.
    var captureShortcuts: [CaptureKind: KeyShortcut] = decoded("captureShortcuts") ?? CaptureKind.defaultShortcuts {
        didSet { encode(captureShortcuts, "captureShortcuts") }
    }
    /// While true, Murmur's shortcuts are off, so that any keys can be pressed to choose one.
    var isChoosingShortcut = false

    /// Counts of words, tokens and cost. Never contains text.
    private(set) var usage: UsageLog = decoded("usage") ?? UsageLog() { didSet { encode(usage, "usage") } }
    var hasCap = UserDefaults.standard.bool(forKey: "hasCap") { didSet { UserDefaults.standard.set(hasCap, forKey: "hasCap") } }
    /// US dollars per calendar month.
    var cap = UserDefaults.standard.object(forKey: "cap") as? Double ?? 5 {
        didSet { UserDefaults.standard.set(cap, forKey: "cap") }
    }

    /// Names and words that speech recognition gets wrong.
    private(set) var dictionary: [DictionaryEntry] = decoded("dictionary") ?? [] { didSet { encode(dictionary, "dictionary") } }

    /// Whether to look for corrected words in the text field after pasting.
    var suggestsWords = UserDefaults.standard.object(forKey: "suggestsWords") as? Bool ?? true {
        didSet { UserDefaults.standard.set(suggestsWords, forKey: "suggestsWords") }
    }

    private(set) var styles: [WritingContext: WritingStyle] = decoded("styles") ?? [:] { didSet { encode(styles, "styles") } }
    /// Apps the user assigned by hand, by bundle ID.
    private(set) var apps: [String: WritingContext] = decoded("apps") ?? [:] { didSet { encode(apps, "apps") } }

    var transformsOn = UserDefaults.standard.object(forKey: "transformsOn") as? Bool ?? true {
        didSet { UserDefaults.standard.set(transformsOn, forKey: "transformsOn") }
    }
    private(set) var transforms: [Transform] = decoded("transforms") ?? Transform.defaults {
        didSet { encode(transforms, "transforms") }
    }
    var autoApply = UserDefaults.standard.bool(forKey: "autoApply") {
        didSet { UserDefaults.standard.set(autoApply, forKey: "autoApply") }
    }
    var autoApplyID: UUID = decoded("autoApplyID") ?? Transform.defaults[1].id { didSet { encode(autoApplyID, "autoApplyID") } }

    /// The transform that runs on every dictation, if that's turned on.
    var autoTransform: Transform? {
        transformsOn && autoApply ? transforms.first { $0.id == autoApplyID } : nil
    }

    // MARK: Usage

    /// Checked before every request, so the one that crosses the cap still finishes.
    var isCapReached: Bool { hasCap && usage.totals(.month).cost >= cap }

    func countDictation(_ text: String, by engine: SpeechEngine) { usage.addDictation(words: UsageLog.words(in: text), by: engine) }

    func countCleanup(of text: String, by model: TextModel) { usage.addWords(UsageLog.words(in: text), cleanedBy: model) }

    func count(_ tokens: TokenUsage) { usage.add(tokens) }

    func countSpeech(seconds: Double) { usage.addSpeech(seconds: seconds) }

    func resetUsage() { usage = UsageLog() }

    // MARK: Languages

    /// Adds a language and switches to it.
    func add(_ added: Language) {
        if !languages.contains(added), languages.count < Transcriber.maximumLanguages { languages.append(added) }
        if languages.contains(added) { language = added }
    }

    /// The last language can't be removed.
    func remove(_ removed: Language) {
        guard languages.count > 1 else { return }
        languages.removeAll { $0 == removed }
        if language == removed { language = languages[0] }
        Task { await Transcriber.release(removed) }
    }

    /// The plain name, or the full one if two regions of the same language are in use.
    func label(for language: Language) -> String {
        languages.filter { $0.code == language.code }.count > 1 ? language.fullName : language.name
    }

    // MARK: Dictionary

    /// Adds or replaces a word.
    func save(_ entry: DictionaryEntry) {
        if let index = dictionary.firstIndex(where: { $0.id == entry.id }) { dictionary[index] = entry } else { dictionary.append(entry) }
    }

    func learn(_ fix: Fix) { dictionary.learn(fix) }

    func delete(_ entry: DictionaryEntry) { dictionary.removeAll { $0.id == entry.id } }

    // MARK: Cleanup prompt

    func setCleanupPrompt(_ text: String) { cleanupPrompt = Polisher.customPrompt(from: text) }

    // MARK: Styles

    func style(for context: WritingContext) -> WritingStyle { styles[context] ?? context.defaultStyle }

    func setStyle(_ style: WritingStyle, for context: WritingContext) { styles[context] = style }

    func style(for app: NSRunningApplication?) -> WritingStyle {
        let bundleID = app?.bundleIdentifier
        let title = WritingContext.isBrowser(bundleID) ? app.flatMap(Self.windowTitle) : nil
        return style(for: .of(bundleID: bundleID, windowTitle: title, custom: apps))
    }

    func assign(_ bundleID: String, to context: WritingContext?) { apps[bundleID] = context }

    /// Used on the spot to recognize web apps, never stored or sent anywhere.
    private static func windowTitle(of app: NSRunningApplication) -> String? {
        let element = AXUIElementCreateApplication(app.processIdentifier)
        AXUIElementSetMessagingTimeout(element, 0.3)
        var window: CFTypeRef?, title: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXFocusedWindowAttribute as CFString, &window) == .success,
              let window, CFGetTypeID(window) == AXUIElementGetTypeID() else { return nil }
        AXUIElementCopyAttributeValue(window as! AXUIElement, kAXTitleAttribute as CFString, &title)
        return title as? String
    }

    // MARK: Transforms

    /// Whether a transform, or showing the last change, already has these keys.
    func usesForTransforms(_ shortcut: KeyShortcut) -> Bool {
        guard transformsOn, shortcut.modifiers.isSubset(of: [.leftOption, .rightOption]) else { return false }
        return shortcut.key == "O" || transforms.contains { $0.digit.map(String.init) == shortcut.key }
    }

    /// Adds or replaces a transform. Its digit is taken away from any other that had it.
    func save(_ transform: Transform) {
        var updated = transforms
        for index in updated.indices where updated[index].digit == transform.digit { updated[index].digit = nil }
        if let index = updated.firstIndex(where: { $0.id == transform.id }) {
            updated[index] = transform
        } else {
            updated.append(transform)
        }
        transforms = updated
    }

    func delete(_ transform: Transform) {
        transforms.removeAll { $0.id == transform.id }
        if autoApplyID == transform.id {
            autoApply = false
            if let first = transforms.first { autoApplyID = first.id }
        }
    }

    func resetTransforms() {
        transforms = Transform.defaults
        if !transforms.contains(where: { $0.id == autoApplyID }) {
            autoApply = false
            autoApplyID = transforms[0].id
        }
    }
}

private func stored<T: RawRepresentable<String>>(_ key: String) -> T? {
    UserDefaults.standard.string(forKey: key).flatMap(T.init)
}

private func store(_ value: some RawRepresentable<String>, _ key: String) {
    UserDefaults.standard.set(value.rawValue, forKey: key)
}

private func decoded<T: Decodable>(_ key: String) -> T? {
    UserDefaults.standard.data(forKey: key).flatMap { try? JSONDecoder().decode(T.self, from: $0) }
}

private func encode(_ value: some Encodable, _ key: String) {
    UserDefaults.standard.set(try? JSONEncoder().encode(value), forKey: key)
}

import AppKit
import AVFAudio
import MurmurCore

/// Runs a dictation from key press to paste.
@MainActor @Observable
final class DictationController {
    enum State { case idle, recording, working }

    /// Moments the recording pill reacts to.
    enum Feedback {
        case recording(LevelMeter, Language), working, done, cancelled, copied(String), message(String)
    }

    private struct Recording {
        let recorder: Recorder
        let transcript: Task<Heard, any Error>
        let target: NSRunningApplication?
        let language: Language
        let style: WritingStyle
        let limit: Task<Void, any Error>
    }

    @ObservationIgnored var onStateChange: ((State) -> Void)?
    @ObservationIgnored var onFeedback: ((Feedback) -> Void)?
    /// Where text goes if a dictation starts while Murmur's own panel is in front.
    @ObservationIgnored var fallbackTarget: NSRunningApplication?
    /// Whether Murmur's own window in front has a field for dictations, as the setup does.
    @ObservationIgnored var takesDictation: () -> Bool = { false }
    /// One line for the panel about the last problem. Never contains dictated text.
    private(set) var notice: String?
    /// An account or key problem with cleaning up text, until that works again or the key changes.
    private(set) var apiProblem: PolishError.Remedy?
    /// The same for OpenAI's speech recognition.
    private(set) var speechProblem: PolishError.Remedy?
    /// Makes the panel point out the missing key.
    var keyNudge = false
    /// Kept in memory only.
    private(set) var lastDictation: String?
    /// The last text that was rewritten. Kept in memory only.
    private(set) var lastChange: TextChange?
    private(set) var downloading: Language?
    /// Words the user corrected by typing, waiting for a yes or no. Kept in memory only.
    private(set) var suggestions: [Fix] = [] { didSet { if suggestions.first != oldValue.first { onSuggestion?(suggestions.first) } } }
    @ObservationIgnored var onSuggestion: ((Fix?) -> Void)?

    private let settings: Settings
    private let polisher: Polisher
    private let openAI: OpenAITranscriber
    private var recording: Recording? { didSet { stateChanged() } }
    private var pending = 0 { didSet { stateChanged() } }
    private var lastPaste: Task<Void, Never>?
    private let fixes = FixWatcher()
    /// Helps the AI understand the next dictation. Kept in memory only.
    private var recent = RecentDictations()
    /// Lowercased words not to suggest again until Murmur restarts.
    private var declined: Set<String> = []
    /// The provider whose missing key was already mentioned in the pill, so it isn't repeated every time.
    private var mentionedKey: Provider?
    /// Whether a dictation went without cleanup for lack of a key since the panel was last open.
    private var missedKey = false

    init(settings: Settings) {
        self.settings = settings
        polisher = Polisher(onUsage: { usage in Task { @MainActor in settings.count(usage) } })
        openAI = OpenAITranscriber(onUsage: { seconds in Task { @MainActor in settings.countSpeech(seconds: seconds) } })
    }

    var state: State {
        if recording != nil { return .recording }
        return pending > 0 ? .working : .idle
    }

    private func stateChanged() { onStateChange?(state) }

    /// Fetches the speech model for the chosen language if it isn't on this Mac yet.
    func prepareLanguage() {
        let language = settings.language
        Task {
            do {
                guard try await Transcriber.needsDownload(language) else { return }
                downloading = language
                defer { if downloading == language { downloading = nil } }
                try await Transcriber.prepare(language)
            } catch {
                notice = "\(language.name) model: \(error.localizedDescription)"
            }
        }
    }

    func handle(_ action: HotkeyTracker.Action) {
        switch action {
        case .none, .lock: break
        case .start: start()
        case .stop: finish()
        case .cancel: cancel()
        }
    }

    private func start() {
        guard recording == nil else { return }
        guard Permissions.microphone else {
            report("Microphone access is off")
            Permissions.requestMicrophone()
            return
        }
        // Note the target first: starting the microphone can take a moment.
        let front = NSWorkspace.shared.frontmostApplication
        let target = front == .current && !takesDictation() ? fallbackTarget : front
        let recorder = Recorder()
        do { try recorder.start() } catch {
            report("Couldn't record: \(error.localizedDescription)")
            return
        }
        let transcript = transcribe(recorder.audio)
        // Safety net for a forgotten hands-free recording or a missed key release.
        let limit = Task { [weak self] in
            try await Task.sleep(for: .seconds(600))
            self?.finish()
        }
        recording = Recording(
            recorder: recorder, transcript: transcript, target: target, language: settings.language,
            style: settings.style(for: target), limit: limit)
        onFeedback?(.recording(recorder.meter, settings.language))
    }

    private func transcribe(_ audio: AsyncStream<AudioPiece>) -> Task<Heard, any Error> {
        let language = settings.language
        // Without a key or at the cap, nothing is sent and Apple's recognition is used.
        guard settings.speech == .openAI, !settings.isCapReached, let key = Keychain.apiKey(for: .openAI) else {
            // Transcribing starts right away, so little is left to do on release.
            return Task { Heard(text: try await Transcriber.transcribe(audio, language: language)) }
        }
        let languages = [language] + settings.languages.filter { $0 != language }
        return Task { [openAI, words = settings.dictionary.map(\.word)] in
            try await openAI.transcribe(audio, languages: languages, words: words, apiKey: key) {
                try await Transcriber.transcribe($0, language: language)
            }
        }
    }

    private func cancel() {
        guard let recording else { return }
        recording.limit.cancel()
        recording.transcript.cancel()
        recording.recorder.stop()
        self.recording = nil
        onFeedback?(.cancelled)
    }

    private func finish() {
        guard let recording else { return }
        recording.limit.cancel()
        notice = nil
        pending += 1
        self.recording = nil
        onFeedback?(.working)

        // Dictations are processed side by side but pasted in the order they were spoken.
        let previous = lastPaste
        lastPaste = Task {
            defer { pending -= 1 }
            // Catch the end of the last word: audio arrives in 100 ms pieces.
            try? await Task.sleep(for: .milliseconds(200))
            recording.recorder.stop()
            guard let heard = await heard(recording.transcript) else {
                await previous?.value
                return
            }
            let result = await polished(heard.text, style: recording.style, target: recording.target)
            await previous?.value
            lastDictation = result.text
            let pasted = await Paster.paste(result.text, into: recording.target) {
                if let error = result.error, error != .noKey {
                    apiProblem = report(error, from: settings.model.provider, consequence: "Pasted without polish") ?? apiProblem
                } else if let problem = heard.problem {
                    speechProblem = report(problem, from: .openAI, consequence: "Used Apple's speech recognition") ?? speechProblem
                } else if result.error == .noKey, mentionMissingKey(of: settings.model.provider) {
                    tell(.message("Pasted without polish: \(PolishError.noKey.message(for: settings.model.provider))"))
                } else {
                    tell(.done)
                }
                if let target = recording.target, target != .current { watchForFixes(of: result.text, in: target, language: recording.language) }
            }
            if !pasted { report("Couldn't paste. The text is on your clipboard.") }
        }
    }

    // MARK: Learning words

    /// Learned words only help the AI cleanup, so without it there's nothing to look for.
    private func watchForFixes(of text: String, in app: NSRunningApplication, language: Language) {
        guard settings.suggestsWords, settings.polish || settings.autoTransform != nil else { return fixes.stop() }
        fixes.watch(text, in: app, language: language, dictionary: settings.dictionary, declined: declined) { [weak self] fix in
            guard let self, settings.suggestsWords else { return }
            // The user went on typing the same word.
            suggestions = suggestions.filter { $0.heard != fix.heard && $0.word != fix.word } + [fix]
        }
    }

    func answer(_ fix: Fix, add: Bool) {
        if add { settings.learn(fix) } else { declined.insert(fix.word.lowercased()) }
        suggestions.removeAll { $0.word.lowercased() == fix.word.lowercased() }
    }

    /// Turning suggestions off also drops what's waiting.
    func stopSuggesting() {
        fixes.stop()
        suggestions = []
    }

    /// Rewrites the text selected in the app in front.
    func transform(_ transform: Transform) {
        guard Permissions.accessibility else { return report("Accessibility access is off") }
        if settings.isCapReached { return report("Text not changed: \(PolishError.capReached.message(for: settings.model.provider))") }
        guard let target = NSWorkspace.shared.frontmostApplication, target != .current else {
            return report("Select text in another app first")
        }
        pending += 1
        let previous = lastPaste
        lastPaste = Task {
            defer { pending -= 1 }
            await previous?.value
            guard let original = await Paster.copySelection() else {
                return report("Select some text first, then press the shortcut")
            }
            tell(.working)
            let model = settings.model
            let result = await polisher.transform(original, with: transform, model: model, apiKey: Keychain.apiKey(for: model.provider))
            if let error = result.error {
                apiProblem = report(error, from: model.provider, consequence: "Text not changed") ?? apiProblem
                return
            }
            notice = nil
            apiProblem = nil
            lastChange = TextChange(title: transform.name, before: original, after: result.text)
            let pasted = await Paster.paste(result.text, into: target) { tell(.done) }
            if !pasted { report("Couldn't paste. The text is on your clipboard.") }
        }
    }

    private func heard(_ transcript: Task<Heard, any Error>) async -> Heard? {
        let heard: Heard
        do { heard = try await transcript.value } catch {
            report("Transcription failed: \(error.localizedDescription)")
            return nil
        }
        if heard.text.isEmpty {
            report("No speech heard")
            return nil
        }
        if heard.byOpenAI { speechProblem = nil }
        settings.countDictation(heard.text, by: heard.byOpenAI ? .openAI : .apple)
        return heard
    }

    private func polished(_ heard: String, style: WritingStyle, target: NSRunningApplication?) async -> PolishResult {
        let dictionary = settings.dictionary
        let raw = dictionary.corrected(heard)
        guard settings.autoTransform != nil || settings.polish else { return PolishResult(text: raw, error: nil) }
        if settings.isCapReached { return PolishResult(text: raw, error: .capReached) }

        let model = settings.model, key = Keychain.apiKey(for: model.provider)
        let app = target?.bundleIdentifier
        let context = DictationContext(app: target?.localizedName, earlier: recent.texts(for: app, provider: model.provider))
        let result: PolishResult
        let title: String
        if let transform = settings.autoTransform {
            title = transform.name
            result = await polisher.transform(
                raw, with: transform, isTranscript: true, dictionary: dictionary, context: context, model: model, apiKey: key)
        } else {
            title = "Dictation"
            result = await polisher.polish(
                raw, style: style, dictionary: dictionary, context: context, prompt: settings.cleanupPrompt, model: model, apiKey: key)
        }
        if result.error == nil {
            apiProblem = nil
            settings.countCleanup(of: heard, by: model)
            // Only text the provider has already seen, so nothing dictated without AI is sent later.
            recent.add(result.text, app: app, provider: model.provider)
            lastChange = TextChange(title: title, before: heard, after: result.text)
        }
        return result
    }

    /// Forgets problems that were about an old key or a service that's no longer used.
    func forgetProblems() {
        apiProblem = nil
        speechProblem = nil
        mentionedKey = nil
    }

    /// Whether the pill should say that there's no key: once per provider, until something about the keys changes.
    private func mentionMissingKey(of provider: Provider) -> Bool {
        // The setup has its own step for the key, after the test dictation.
        guard settings.setup == .finished else { return false }
        missedKey = true
        defer { mentionedKey = provider }
        return mentionedKey != provider
    }

    func panelWillOpen() {
        if missedKey { keyNudge = true }
        missedKey = false
    }

    /// Problems that need action get their own card in the panel, which outlasts the next dictation.
    private func report(_ error: PolishError, from provider: Provider, consequence: String) -> PolishError.Remedy? {
        let problem = "\(consequence): \(error.message(for: provider))"
        guard let remedy = error.remedy(for: provider) else {
            report(problem)
            return nil
        }
        notice = nil
        tell(.message(problem))
        return remedy
    }

    private func report(_ problem: String) {
        notice = problem
        tell(.message(problem))
    }

    /// News about an earlier dictation must not cover up one that's being recorded.
    private func tell(_ feedback: Feedback) {
        if recording == nil { onFeedback?(feedback) }
    }
}

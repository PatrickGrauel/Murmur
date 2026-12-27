import AppKit
import MurmurCore

/// Runs a dictation from key press to paste.
@MainActor @Observable
final class DictationController {
    enum State { case idle, recording, working }

    /// Moments the recording pill reacts to.
    enum Feedback {
        case recording(LevelMeter, Language), locked, working, done, cancelled, message(String)
    }

    private struct Recording {
        let recorder: Recorder
        let transcript: Task<String, any Error>
        let target: NSRunningApplication?
        let style: WritingStyle
        let limit: Task<Void, any Error>
    }

    @ObservationIgnored var onStateChange: ((State) -> Void)?
    @ObservationIgnored var onFeedback: ((Feedback) -> Void)?
    /// Where text goes if a dictation starts while Murmur's own panel is in front.
    @ObservationIgnored var fallbackTarget: NSRunningApplication?
    /// One line for the panel about the last problem. Never contains dictated text.
    private(set) var notice: String?
    /// Kept in memory only.
    private(set) var lastDictation: String?
    /// The last thing Claude rewrote. Kept in memory only.
    private(set) var lastChange: TextChange?
    private(set) var downloading: Language?

    private let settings: Settings
    private let polisher: Polisher
    private var recording: Recording? { didSet { stateChanged() } }
    private var pending = 0 { didSet { stateChanged() } }
    private var lastPaste: Task<Void, Never>?

    init(settings: Settings) {
        self.settings = settings
        polisher = Polisher(onUsage: { usage in Task { @MainActor in settings.count(usage) } })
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
        case .none: break
        case .start: start()
        case .lock: if recording != nil { onFeedback?(.locked) }
        case .stop: finish()
        case .cancel: cancel()
        }
    }

    private func start() {
        guard recording == nil else { return }
        guard Permissions.microphone else {
            report("Microphone access is off")
            Permissions.request()
            return
        }
        // Note the target first: starting the microphone can take a moment.
        let front = NSWorkspace.shared.frontmostApplication
        let target = front == .current ? fallbackTarget : front
        let recorder = Recorder()
        do { try recorder.start() } catch {
            report("Couldn't record: \(error.localizedDescription)")
            return
        }
        // Transcribing starts right away, so little is left to do on release.
        let transcript = Task { [language = settings.language, audio = recorder.audio] in
            try await Transcriber.transcribe(audio, language: language)
        }
        // Safety net for a forgotten hands-free recording or a missed key release.
        let limit = Task { [weak self] in
            try await Task.sleep(for: .seconds(600))
            self?.finish()
        }
        recording = Recording(
            recorder: recorder, transcript: transcript, target: target, style: settings.style(for: target),
            limit: limit)
        onFeedback?(.recording(recorder.meter, settings.language))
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
            let result = await text(from: recording.transcript, style: recording.style)
            await previous?.value
            guard let result else { return }
            lastDictation = result.text
            let pasted = await Paster.paste(result.text, into: recording.target) {
                if let error = result.error, error != .noKey {
                    report("Pasted without polish: \(error.message)")
                } else {
                    tell(.done)
                }
            }
            if !pasted { report("Couldn't paste. The text is on your clipboard.") }
        }
    }

    /// Rewrites the text selected in the app in front.
    func transform(_ transform: Transform) {
        guard Permissions.accessibility else { return report("Accessibility access is off") }
        if settings.isCapReached { return report("Text not changed: \(PolishError.capReached.message)") }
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
            let result = await polisher.transform(original, with: transform, model: settings.model, apiKey: Keychain.apiKey)
            if let error = result.error { return report("Text not changed: \(error.message)") }
            notice = nil
            lastChange = TextChange(title: transform.name, before: original, after: result.text)
            let pasted = await Paster.paste(result.text, into: target) { tell(.done) }
            if !pasted { report("Couldn't paste. The text is on your clipboard.") }
        }
    }

    private func text(from transcript: Task<String, any Error>, style: WritingStyle) async -> PolishResult? {
        let raw: String
        do { raw = try await transcript.value } catch {
            report("Transcription failed: \(error.localizedDescription)")
            return nil
        }
        if raw.isEmpty {
            report("No speech heard")
            return nil
        }
        settings.countDictation(raw)
        guard settings.autoTransform != nil || settings.polish else { return PolishResult(text: raw, error: nil) }
        if settings.isCapReached { return PolishResult(text: raw, error: .capReached) }

        let result: PolishResult
        let title: String
        if let transform = settings.autoTransform {
            title = transform.name
            result = await polisher.transform(
                raw, with: transform, isTranscript: true, model: settings.model, apiKey: Keychain.apiKey)
        } else {
            title = "Dictation"
            result = await polisher.polish(raw, style: style, model: settings.model, apiKey: Keychain.apiKey)
        }
        if result.error == nil { lastChange = TextChange(title: title, before: raw, after: result.text) }
        return result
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

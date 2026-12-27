import AppKit
import MurmurCore

/// Runs a dictation from key press to paste.
@MainActor
final class DictationController {
    enum State { case idle, recording, working }

    private struct Recording {
        let recorder: Recorder
        let transcript: Task<String, any Error>
        let target: NSRunningApplication?
        let started: ContinuousClock.Instant
        let limit: Task<Void, any Error>
    }

    var onStateChange: ((State) -> Void)?
    /// One line for the menu about the last problem. Never contains dictated text.
    private(set) var notice: String?
    /// Kept in memory only.
    private(set) var lastDictation: String?
    private(set) var downloading: Language?

    private let settings: Settings
    private let polisher = Polisher()
    private var recording: Recording? { didSet { stateChanged() } }
    private var pending = 0 { didSet { stateChanged() } }
    private var lastPaste: Task<Void, Never>?

    init(settings: Settings) { self.settings = settings }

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
        case .stop: finish()
        case .cancel: cancel()
        }
    }

    private func start() {
        guard recording == nil else { return }
        guard Permissions.microphone else {
            notice = "Microphone access is off"
            Permissions.request()
            return
        }
        // Note the target first: starting the microphone can take a moment.
        let target = NSWorkspace.shared.frontmostApplication
        let recorder = Recorder()
        do { try recorder.start() } catch {
            notice = "Couldn't record: \(error.localizedDescription)"
            return
        }
        // Transcribing starts right away, so little is left to do on release.
        let transcript = Task { [language = settings.language, audio = recorder.audio] in
            try await Transcriber.transcribe(audio, language: language)
        }
        // Safety net in case the key release is never seen.
        let limit = Task { [weak self] in
            try await Task.sleep(for: .seconds(600))
            self?.finish()
        }
        recording = Recording(
            recorder: recorder, transcript: transcript, target: target, started: .now, limit: limit)
    }

    private func cancel() {
        guard let recording else { return }
        recording.limit.cancel()
        recording.transcript.cancel()
        recording.recorder.stop()
        self.recording = nil
    }

    private func finish() {
        guard let recording else { return }
        // A brief tap isn't a dictation.
        guard recording.started.duration(to: .now) > .milliseconds(300) else { return cancel() }
        recording.limit.cancel()
        notice = nil
        pending += 1
        self.recording = nil

        // Dictations are processed side by side but pasted in the order they were spoken.
        let previous = lastPaste
        lastPaste = Task {
            defer { pending -= 1 }
            // Catch the end of the last word: audio arrives in 100 ms pieces.
            try? await Task.sleep(for: .milliseconds(200))
            recording.recorder.stop()
            let text = await text(from: recording.transcript)
            await previous?.value
            guard let text else { return }
            lastDictation = text
            if await !Paster.paste(text, into: recording.target) {
                notice = "Couldn't paste. The text is on your clipboard."
            }
        }
    }

    private func text(from transcript: Task<String, any Error>) async -> String? {
        let raw: String
        do { raw = try await transcript.value } catch {
            notice = "Transcription failed: \(error.localizedDescription)"
            return nil
        }
        if raw.isEmpty {
            notice = "No speech heard"
            return nil
        }
        guard settings.polish else { return raw }
        let result = await polisher.polish(raw, apiKey: Keychain.apiKey)
        if let error = result.error { notice = "Pasted without polish: \(error.message)" }
        return result.text
    }
}

/// The two preferences that survive a restart.
@MainActor
final class Settings {
    private let defaults = UserDefaults.standard

    var language: Language {
        get { defaults.string(forKey: "language").flatMap(Language.init) ?? .english }
        set { defaults.set(newValue.rawValue, forKey: "language") }
    }

    var polish: Bool {
        get { defaults.object(forKey: "polish") as? Bool ?? true }
        set { defaults.set(newValue, forKey: "polish") }
    }
}

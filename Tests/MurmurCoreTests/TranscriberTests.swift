import AVFAudio
import Foundation
import Testing
@testable import MurmurCore

/// Speaks text with `say` and streams it through the same path as the microphone.
/// Downloads the speech models on first run.
@Suite(.serialized)
struct TranscriberTests {
    @Test func english() async throws {
        let text = try await transcribe(
            "Can you send me the report on Tuesday? The meeting starts at the office tomorrow morning.",
            voice: "Samantha", language: .english)
        print("EN:", text)
        for word in ["report", "tuesday", "meeting", "office", "tomorrow", "morning"] {
            #expect(text.lowercased().contains(word))
        }
    }

    @Test func german() async throws {
        let text = try await transcribe(
            "Können wir das Gespräch auf Mittwoch verschieben? Ich bin morgen früh leider nicht im Büro.",
            voice: "Anna", language: .german)
        print("DE:", text)
        for word in ["können", "gespräch", "mittwoch", "verschieben", "morgen", "büro"] {
            #expect(text.lowercased().contains(word))
        }
    }

    /// Without a key nothing is sent, and Apple's recognition gets the converted recording.
    @Test func fallbackUnderstandsTheConvertedRecording() async throws {
        let audio = try speech("Können wir das Gespräch auf Mittwoch verschieben?", voice: "Anna")
        let heard = try await OpenAITranscriber().transcribe(audio, languages: [.german], words: [], apiKey: nil) {
            try await Transcriber.transcribe($0, language: .german)
        }
        print("DE fallback:", heard.text)
        #expect(heard.problem == .noKey && !heard.byOpenAI)
        for word in ["gespräch", "mittwoch", "verschieben"] { #expect(heard.text.lowercased().contains(word)) }
    }

    @Test func offersFrenchAmongOthers() async {
        let languages = await Transcriber.supportedLanguages()
        #expect(languages.contains(Language(rawValue: "fr-FR")))
        #expect(languages.contains(.english) && languages.contains(.german))
        #expect(Language(rawValue: "fr-FR").name == "French" && Language(rawValue: "fr-FR").shortName == "FR")
    }

    @Test func french() async throws {
        let text = try await transcribe(
            "Est-ce que tu peux m'envoyer le rapport demain matin ? La réunion commence à dix heures.",
            voice: "Thomas", language: Language(rawValue: "fr-FR"))
        print("FR:", text)
        for word in ["envoyer", "rapport", "demain", "matin", "réunion"] {
            #expect(text.lowercased().contains(word))
        }
    }

    @Test(.timeLimit(.minutes(1))) func noAudioGivesNoText() async throws {
        let (audio, continuation) = AsyncStream<AudioPiece>.makeStream()
        continuation.finish()
        #expect(try await Transcriber.transcribe(audio, language: .english).isEmpty)
    }

    @Test(.timeLimit(.minutes(1))) func silenceGivesNoText() async throws {
        let format = AVAudioFormat(standardFormatWithSampleRate: 48_000, channels: 1)!
        let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 96_000)!
        buffer.frameLength = 96_000
        let (audio, continuation) = AsyncStream<AudioPiece>.makeStream()
        continuation.yield(AudioPiece(copying: buffer))
        continuation.finish()
        #expect(try await Transcriber.transcribe(audio, language: .english).isEmpty)
    }

    @Test(.timeLimit(.minutes(1))) func cancellingStopsPromptly() async throws {
        let (audio, continuation) = AsyncStream<AudioPiece>.makeStream()
        let task = Task { try await Transcriber.transcribe(audio, language: .english) }
        try await Task.sleep(for: .milliseconds(500))
        task.cancel()
        await #expect(throws: (any Error).self) { try await task.value }
        continuation.finish()
    }

    private func transcribe(_ text: String, voice: String, language: Language) async throws -> String {
        try await Transcriber.transcribe(speech(text, voice: voice), language: language)
    }

    private func speech(_ text: String, voice: String) throws -> AsyncStream<AudioPiece> {
        let url = FileManager.default.temporaryDirectory.appending(path: "murmur-\(UUID().uuidString).aiff")
        defer { try? FileManager.default.removeItem(at: url) }
        let say = Process()
        say.executableURL = URL(filePath: "/usr/bin/say")
        say.arguments = ["-v", voice, "-o", url.path, text]
        try say.run()
        say.waitUntilExit()
        try #require(say.terminationStatus == 0)

        let file = try AVAudioFile(forReading: url)
        let (audio, continuation) = AsyncStream<AudioPiece>.makeStream()
        while file.framePosition < file.length {
            let buffer = try #require(AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: 2048))
            try file.read(into: buffer, frameCount: 2048)
            continuation.yield(AudioPiece(copying: buffer))
        }
        continuation.finish()
        return audio
    }
}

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

    @Test(.timeLimit(.minutes(1))) func noAudioGivesNoText() async throws {
        let (audio, continuation) = AsyncStream<AVReadOnlyAudioPCMBuffer>.makeStream()
        continuation.finish()
        #expect(try await Transcriber.transcribe(audio, language: .english).isEmpty)
    }

    @Test(.timeLimit(.minutes(1))) func silenceGivesNoText() async throws {
        let format = AVAudioFormat(standardFormatWithSampleRate: 48_000, channels: 1)!
        let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 96_000)!
        buffer.frameLength = 96_000
        let (audio, continuation) = AsyncStream<AVReadOnlyAudioPCMBuffer>.makeStream()
        continuation.yield(AVReadOnlyAudioPCMBuffer(copying: buffer))
        continuation.finish()
        #expect(try await Transcriber.transcribe(audio, language: .english).isEmpty)
    }

    @Test(.timeLimit(.minutes(1))) func cancellingStopsPromptly() async throws {
        let (audio, continuation) = AsyncStream<AVReadOnlyAudioPCMBuffer>.makeStream()
        let task = Task { try await Transcriber.transcribe(audio, language: .english) }
        try await Task.sleep(for: .milliseconds(500))
        task.cancel()
        await #expect(throws: (any Error).self) { try await task.value }
        continuation.finish()
    }

    private func transcribe(_ text: String, voice: String, language: Language) async throws -> String {
        let url = FileManager.default.temporaryDirectory.appending(path: "murmur-\(UUID().uuidString).aiff")
        defer { try? FileManager.default.removeItem(at: url) }
        let say = Process()
        say.executableURL = URL(filePath: "/usr/bin/say")
        say.arguments = ["-v", voice, "-o", url.path, text]
        try say.run()
        say.waitUntilExit()
        try #require(say.terminationStatus == 0)

        let file = try AVAudioFile(forReading: url)
        let (audio, continuation) = AsyncStream<AVReadOnlyAudioPCMBuffer>.makeStream()
        while file.framePosition < file.length {
            continuation.yield(try file.read(frameCount: 2048))
        }
        continuation.finish()
        return try await Transcriber.transcribe(audio, language: language)
    }
}

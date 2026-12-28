import AVFAudio
import Foundation
import Synchronization
import Testing
@testable import MurmurCore

/// Part of the serialized suite, because the stub is shared.
extension PolisherTests {
    private var stubbed: URLSessionConfiguration {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [StubAPI.self]
        return configuration
    }

    private func lunaReply(_ part: String, status: String = "completed") -> StubAPI.Response {
        .reply(200, #"{"status":"\#(status)","incomplete_details":null,"output":[{"type":"reasoning","summary":[]},{"type":"message","content":[\#(part)]}],"usage":{"input_tokens":900,"output_tokens":20}}"#)
    }

    private func luna(_ response: StubAPI.Response) async -> PolishResult {
        StubAPI.response = response
        return await Polisher(configuration: stubbed).polish(raw, model: .luna, apiKey: "test-key")
    }

    @Test func lunaUsesTheResponsesAPI() async throws {
        let result = await luna(lunaReply(#"{"type":"output_text","text":"Let's meet Wednesday."}"#))
        #expect(result == PolishResult(text: "Let's meet Wednesday.", error: nil))
        #expect(StubAPI.request?.url == Polisher.openAIEndpoint)
        #expect(StubAPI.request?.value(forHTTPHeaderField: "Authorization") == "Bearer test-key")
        #expect(StubAPI.request?.value(forHTTPHeaderField: "anthropic-version") == nil)
        let sent = try #require(StubAPI.body)
        let body = try #require(try JSONSerialization.jsonObject(with: sent) as? [String: Any])
        #expect(body["model"] as? String == "gpt-6-luna")
        #expect(body["store"] as? Bool == false)
        #expect(body["reasoning"] as? [String: String] == ["effort": "none"])
        #expect((body["input"] as? String)?.contains(raw) == true)
        #expect((body["instructions"] as? String)?.contains("clean up dictated text") == true)
    }

    @Test func lunaFailuresFallBack() async {
        #expect(await luna(lunaReply(#"{"type":"refusal","refusal":"No"}"#)) == PolishResult(text: raw, error: .refused))
        let text = #"{"type":"output_text","text":"Let's"}"#
        #expect(await luna(lunaReply(text, status: "incomplete")) == PolishResult(text: raw, error: .unusableReply))
        #expect(await luna(.reply(200, "not json")) == PolishResult(text: raw, error: .unusableReply))
    }

    @Test(arguments: [
        (401, "invalid_api_key", PolishError.keyRejected), (403, "", .notPermitted), (404, "model_not_found", .http(404)),
        (429, "credit_balance_exhausted", .outOfCredit), (429, "insufficient_quota", .outOfCredit),
        (429, "project_spend_limit_exceeded", .spendLimit), (429, "organization_usage_limit_exceeded", .spendLimit),
        (429, "rate_limit_exceeded", .rateLimited), (429, "slow_down", .rateLimited), (503, "server_is_overloaded", .unavailable(503)),
    ]) func openAIErrorsAreRecognized(status: Int, code: String, error: PolishError) async {
        #expect(await luna(.reply(status, #"{"error":{"code":"\#(code)","message":"x"}}"#)) == PolishResult(text: raw, error: error))
    }

    @Test func eachProviderHasItsOwnPages() {
        #expect(PolishError.outOfCredit.remedy(for: .openAI)?.url.host() == "platform.openai.com")
        #expect(PolishError.outOfCredit.remedy(for: .anthropic)?.url.host() == "platform.claude.com")
        #expect(PolishError.timedOut.message(for: .openAI) == "OpenAI took too long")
        #expect(TextModel.luna.provider == .openAI && TextModel.haiku.provider == .anthropic)
    }

    // MARK: Speech

    /// A 440 Hz tone, or silence, as a stereo microphone would deliver it.
    private func audio(seconds: Double, volume: Float = 0.3) -> AsyncStream<AVReadOnlyAudioPCMBuffer> {
        let format = AVAudioFormat(standardFormatWithSampleRate: 48_000, channels: 2)!
        let (stream, continuation) = AsyncStream<AVReadOnlyAudioPCMBuffer>.makeStream()
        for piece in 0..<Int(seconds * 10) {
            let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 4800)!
            buffer.frameLength = 4800
            for channel in 0..<2 {
                for frame in 0..<4800 {
                    buffer.floatChannelData![channel][frame] = volume * sin(2 * .pi * 440 * Float(piece * 4800 + frame) / 48_000)
                }
            }
            continuation.yield(AVReadOnlyAudioPCMBuffer(copying: buffer))
        }
        continuation.finish()
        return stream
    }

    @Test func speechIsSentWithHintsAndCounted() async throws {
        StubAPI.response = .reply(200, #"{"text":" Hallo Agung. ","languages":[{"code":"de"}]}"#)
        let lengths = Mutex<[Double]>([])
        let heard = try await OpenAITranscriber(configuration: stubbed, onUsage: { seconds in lengths.withLock { $0.append(seconds) } }).transcribe(
            audio(seconds: 2), languages: [.german, .english, Language(rawValue: "en-GB")], words: ["Agung", "a<b"], apiKey: "test-key"
        ) { _ in "fallback" }
        #expect(heard == Heard(text: "Hallo Agung.", byOpenAI: true))
        #expect(StubAPI.request?.url == OpenAITranscriber.endpoint)
        let seconds = try #require(lengths.withLock { $0 }.first)
        #expect(abs(seconds - 2) < 0.02)

        let sent = try #require(StubAPI.body)
        let text = String(decoding: sent, as: UTF8.self)
        #expect(text.contains("gpt-transcribe") && text.contains("name=\"keywords[]\"\r\n\r\nAgung\r\n"))
        #expect(!text.contains("a<b"))
        #expect(text.components(separatedBy: "name=\"languages[]\"").count == 3)

        // The file must be a WAV that holds the two seconds.
        let start = try #require(sent.range(of: Data("RIFF".utf8))).lowerBound
        let end = try #require(sent.range(of: Data("\r\n--murmur-".utf8), options: .backwards)).lowerBound
        let url = FileManager.default.temporaryDirectory.appending(path: "murmur-\(UUID().uuidString).wav")
        defer { try? FileManager.default.removeItem(at: url) }
        try sent[start..<end].write(to: url)
        let file = try AVAudioFile(forReading: url)
        #expect(file.fileFormat.sampleRate == 16_000 && file.fileFormat.channelCount == 1)
        #expect(abs(Double(file.length) / 16_000 - 2) < 0.02)
    }

    @Test func silenceIsNeverSent() async throws {
        StubAPI.request = nil
        let heard = try await OpenAITranscriber(configuration: stubbed).transcribe(
            audio(seconds: 1, volume: 0), languages: [.english], words: [], apiKey: "test-key") { _ in "fallback" }
        #expect(heard.text.isEmpty && StubAPI.request == nil)
    }

    @Test func failedSpeechFallsBackWithTheWholeRecording() async throws {
        let responses: [(StubAPI.Response, PolishError)] = [
            (.reply(401, "{}"), .keyRejected), (.failure(.notConnectedToInternet), .offline), (.never, .timedOut),
        ]
        for (response, error) in responses {
            StubAPI.response = response
            let heard = try await OpenAITranscriber(configuration: stubbed, timeout: .milliseconds(300)).transcribe(
                audio(seconds: 2.5), languages: [.english], words: [], apiKey: "test-key"
            ) { audio in
                var frames = 0
                for await buffer in audio { frames += Int(buffer.frameLength) }
                return abs(frames - 40_000) < 400 ? "all of it" : "\(frames) frames"
            }
            #expect(heard == Heard(text: "all of it", problem: error))
        }
    }

    @Test func cancelledSpeechIsNotSent() async throws {
        StubAPI.request = nil
        let (audio, continuation) = AsyncStream<AVReadOnlyAudioPCMBuffer>.makeStream()
        let transcriber = OpenAITranscriber(configuration: stubbed)
        let task = Task { try await transcriber.transcribe(audio, languages: [.english], words: [], apiKey: "test-key") { _ in "fallback" } }
        try await Task.sleep(for: .milliseconds(50))
        task.cancel()
        await #expect(throws: CancellationError.self) { try await task.value }
        continuation.finish()
        #expect(StubAPI.request == nil)
    }

    /// Talks to the real API with a made-up key.
    @Test func realOpenAIRejectsAMadeUpKey() async throws {
        let result = await Polisher().polish(raw, model: .luna, apiKey: "sk-not-a-real-key")
        #expect(result == PolishResult(text: raw, error: .keyRejected))
        let heard = try await OpenAITranscriber().transcribe(
            audio(seconds: 1), languages: [.german, .english], words: ["Agung"], apiKey: "sk-not-a-real-key") { _ in "fallback" }
        #expect(heard == Heard(text: "fallback", problem: .keyRejected))
    }
}

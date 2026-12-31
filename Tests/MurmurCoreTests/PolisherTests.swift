import Foundation
import Synchronization
import Testing
@testable import MurmurCore

/// Answers requests locally instead of calling the API.
final class StubAPI: URLProtocol, @unchecked Sendable {
    enum Response: Sendable {
        case reply(Int, String)
        case failure(URLError.Code)
        case never
    }

    nonisolated(unsafe) static var response = Response.never
    nonisolated(unsafe) static var request: URLRequest?
    nonisolated(unsafe) static var body: Data?

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}

    override func startLoading() {
        Self.request = request
        if let stream = request.httpBodyStream {
            stream.open()
            var data = Data(), chunk = [UInt8](repeating: 0, count: 4096)
            while case let count = stream.read(&chunk, maxLength: chunk.count), count > 0 { data.append(chunk, count: count) }
            Self.body = data
        }
        switch Self.response {
        case .reply(let status, let json):
            let response = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: Data(json.utf8))
            client?.urlProtocolDidFinishLoading(self)
        case .failure(let code):
            client?.urlProtocol(self, didFailWithError: URLError(code))
        case .never:
            break
        }
    }
}

@Suite(.serialized)
struct PolisherTests {
    let raw = "um let's meet Tuesday no Wednesday"

    private func polish(_ response: StubAPI.Response, key: String? = "test-key", timeout: Duration? = nil) async -> PolishResult {
        StubAPI.response = response
        StubAPI.request = nil
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [StubAPI.self]
        return await Polisher(configuration: configuration, timeout: timeout).polish(raw, apiKey: key)
    }

    private func reply(_ text: String, stop: String = "end_turn") -> StubAPI.Response {
        .reply(200, #"{"type":"message","content":[{"type":"thinking","thinking":""},{"type":"text","text":"\#(text)"}],"stop_reason":"\#(stop)","usage":{"input_tokens":900,"output_tokens":20}}"#)
    }

    @Test func successReturnsPolishedText() async throws {
        #expect(await polish(reply("Let's meet Wednesday.")) == PolishResult(text: "Let's meet Wednesday.", error: nil))
        #expect(StubAPI.request?.value(forHTTPHeaderField: "anthropic-version") == "2026-10-21")
        #expect(StubAPI.request?.value(forHTTPHeaderField: "Authorization") == "Bearer test-key")
        let sent = try #require(StubAPI.body)
        let body = try #require(try JSONSerialization.jsonObject(with: sent) as? [String: Any])
        #expect(body["model"] as? String == "claude-haiku-5-5")
        #expect(body["thinking"] as? [String: String] == ["type": "disabled"])
        #expect(body["output_config"] as? [String: String] == ["effort": "low"])
    }

    @Test func missingKeySendsNothing() async {
        #expect(await polish(reply("x"), key: nil) == PolishResult(text: raw, error: .noKey))
        #expect(await polish(reply("x"), key: "") == PolishResult(text: raw, error: .noKey))
        #expect(PolishError.noKey.message(for: .openAI) == "no OpenAI API key")
        #expect(StubAPI.request == nil)
    }

    @Test(arguments: [
        (400, PolishError.http(400)), (401, .keyRejected), (402, .billing), (403, .notPermitted), (404, .http(404)),
        (429, .rateLimited), (500, .unavailable(500)), (529, .unavailable(529)),
    ]) func httpErrorsFallBack(status: Int, error: PolishError) async {
        #expect(await polish(.reply(status, #"{"type":"error"}"#)) == PolishResult(text: raw, error: error))
        #expect(await polish(.reply(status, "<html>")) == PolishResult(text: raw, error: error))
    }

    /// Error messages as documented by Anthropic.
    @Test(arguments: [
        (400, "Your credit balance is too low to access the Anthropic API. Please go to Plans & Billing to upgrade or purchase credits.", "", PolishError.outOfCredit),
        (400, "You have reached your specified API usage limits. You will regain access on 2027-01-01 at 00:00 UTC.", "", .spendLimit),
        (400, "You have reached your specified workspace API usage limits.", "", .spendLimit),
        (400, "This API key is not scoped to a workspace, so this request must include the anthropic-workspace-id header", "", .keyNeedsWorkspace),
        (429, "You have reached your API usage limits", #","details":{"error_code":"enforced_spend_limit_reached"}"#, .spendLimit),
        (429, "Slow down", #","details":{"error_code":"ramp_limit_exceeded"}"#, .rateLimited),
    ]) func accountProblemsAreRecognized(status: Int, message: String, details: String, error: PolishError) async {
        let body = #"{"type":"error","error":{"type":"some_error","message":"\#(message)"\#(details)},"request_id":"req_1"}"#
        #expect(await polish(.reply(status, body)) == PolishResult(text: raw, error: error))
    }

    @Test func onlyLastingProblemsHaveARemedy() {
        for error in [PolishError.outOfCredit, .billing, .spendLimit, .keyRejected, .keyNeedsWorkspace, .notPermitted] {
            #expect(error.remedy(for: .anthropic) != nil)
        }
        for error in [PolishError.rateLimited, .unavailable(529), .timedOut, .offline, .refused, .unusableReply, .http(400)] {
            #expect(error.remedy(for: .anthropic) == nil)
        }
    }

    @Test func offlineFallsBack() async {
        #expect(await polish(.failure(.notConnectedToInternet)) == PolishResult(text: raw, error: .offline))
    }

    @Test func timeoutFallsBack() async {
        #expect(await polish(.never, timeout: .milliseconds(200)) == PolishResult(text: raw, error: .timedOut))
    }

    @Test func refusalFallsBack() async {
        #expect(await polish(reply("I can't help", stop: "refusal")) == PolishResult(text: raw, error: .refused))
    }

    @Test func unusableRepliesFallBack() async {
        let unusable = PolishResult(text: raw, error: .unusableReply)
        #expect(await polish(reply("Let's me", stop: "max_tokens")) == unusable)
        #expect(await polish(reply("")) == unusable)
        #expect(await polish(reply(String(repeating: "An answer. ", count: 50))) == unusable)
        #expect(await polish(.reply(200, "not json")) == unusable)
    }

    @Test func styleIsPartOfTheRequest() async throws {
        StubAPI.response = reply("hey")
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [StubAPI.self]
        _ = await Polisher(configuration: configuration).polish(
            raw, style: .veryCasual, dictionary: [DictionaryEntry(word: "Agung")], apiKey: "test-key")
        let sent = String(decoding: try #require(StubAPI.body), as: UTF8.self)
        #expect(sent.contains("very casual message") && sent.contains("- Agung"))
    }

    @Test func transformSendsItsPromptAndMayExpandTheText() async throws {
        let long = String(repeating: "Longer text. ", count: 60).trimmingCharacters(in: .whitespaces)
        StubAPI.response = reply(long)
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [StubAPI.self]
        let polisher = Polisher(configuration: configuration)
        let transform = Transform(name: "Test", summary: "", prompt: "Make it rhyme", digit: nil)
        #expect(await polisher.transform(raw, with: transform, apiKey: "test-key") == PolishResult(text: long, error: nil))
        let sent = String(decoding: try #require(StubAPI.body), as: UTF8.self)
        #expect(sent.contains("Make it rhyme") && !sent.contains("raw speech transcript"))

        StubAPI.response = .reply(529, "{}")
        #expect(await polisher.transform(raw, with: transform, apiKey: "test-key") == PolishResult(text: raw, error: .unavailable(529)))
    }

    @Test func misheardWordsAreRepairedInTranscriptsOnly() async throws {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [StubAPI.self]
        let polisher = Polisher(configuration: configuration)
        let transform = Transform(name: "Test", summary: "", prompt: "Make it rhyme", digit: nil)
        func sent() throws -> String { String(decoding: try #require(StubAPI.body), as: UTF8.self) }
        StubAPI.response = reply("x")
        _ = await polisher.polish(raw, apiKey: "test-key")
        #expect(try sent().contains("Repair misheard words"))
        _ = await polisher.transform(raw, with: transform, isTranscript: true, apiKey: "test-key")
        #expect(try sent().contains("Repair misheard words"))
        // Text the user selected was typed, not heard.
        _ = await polisher.transform(raw, with: transform, apiKey: "test-key")
        #expect(try !sent().contains("Repair misheard words"))
    }

    @Test func contextGoesAlongWithTranscriptsOnly() async throws {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [StubAPI.self]
        let polisher = Polisher(configuration: configuration)
        let transform = Transform(name: "Test", summary: "", prompt: "Make it rhyme", digit: nil)
        let context = DictationContext(app: "Xcode", earlier: ["Fix the build."])
        func sent() throws -> (system: String, message: String) {
            let body = try JSONSerialization.jsonObject(with: try #require(StubAPI.body)) as? [String: Any]
            let messages = body?["messages"] as? [[String: String]]
            return (try #require(body?["system"] as? String), try #require(messages?.first?["content"]))
        }
        let expected = "<context>\nApp: Xcode\nEarlier dictations, oldest first:\n- Fix the build.\n</context>\n\n"
        StubAPI.response = reply("x")
        _ = await polisher.polish(raw, context: context, apiKey: "test-key")
        #expect(try sent().message == expected + "<transcript>\n\(raw)\n</transcript>")
        #expect(try sent().system.contains("<context>"))
        _ = await polisher.transform(raw, with: transform, isTranscript: true, context: context, apiKey: "test-key")
        #expect(try sent().message.hasPrefix(expected))
        #expect(try sent().system.contains("<context>"))
        _ = await polisher.transform(raw, with: transform, context: context, apiKey: "test-key")
        #expect(try !sent().message.contains("<context>") && !sent().system.contains("<context>"))
        _ = await polisher.polish(raw, apiKey: "test-key")
        #expect(try !sent().message.contains("<context>") && !sent().system.contains("<context>"))
    }

    @Test func ownPromptReplacesTheDefault() async throws {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [StubAPI.self]
        let polisher = Polisher(configuration: configuration)
        func system() throws -> String {
            let body = try JSONSerialization.jsonObject(with: try #require(StubAPI.body)) as? [String: Any]
            return try #require(body?["system"] as? String)
        }
        StubAPI.response = reply("x")
        _ = await polisher.polish(
            raw, style: .veryCasual, dictionary: [DictionaryEntry(word: "Agung")],
            context: DictationContext(app: "Xcode"), prompt: "Only fix commas.", apiKey: "test-key")
        let own = try system()
        #expect(own.hasPrefix("Only fix commas.") && !own.contains("Repair misheard words"))
        // What the app adds by itself stays.
        for part in ["<transcript>", "nothing else", "very casual message", "- Agung", "<context>"] { #expect(own.contains(part)) }
        _ = await polisher.polish(raw, apiKey: "test-key")
        #expect(try system().hasPrefix(Polisher.defaultPrompt))
    }

    @Test func defaultPromptIsNotStored() {
        #expect(Polisher.customPrompt(from: Polisher.defaultPrompt + "\n") == nil)
        #expect(Polisher.customPrompt(from: " \n") == nil)
        #expect(Polisher.customPrompt(from: " Only fix commas.\n") == "Only fix commas.")
    }

    @Test func usageIsReportedEvenForUnusableReplies() async throws {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [StubAPI.self]
        let reported = Mutex<[TokenUsage]>([])
        let polisher = Polisher(configuration: configuration, onUsage: { usage in reported.withLock { $0.append(usage) } })
        StubAPI.response = reply("Let's meet Wednesday.")
        _ = await polisher.polish(raw, apiKey: "test-key")
        // An unusable reply still costs money.
        StubAPI.response = reply("", stop: "refusal")
        _ = await polisher.polish(raw, apiKey: "test-key")
        #expect(reported.withLock { $0 } == Array(repeating: TokenUsage(model: .haiku, input: 900, output: 20), count: 2))
    }

    /// Talks to the real API with a made-up key.
    @Test func realServerRejectingTheKeyFallsBack() async {
        let result = await Polisher().polish(raw, apiKey: "sk-ant-not-a-real-key")
        #expect(result == PolishResult(text: raw, error: .keyRejected))
    }
}

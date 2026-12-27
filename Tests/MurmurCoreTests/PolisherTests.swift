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
        #expect(StubAPI.request == nil)
    }

    @Test(arguments: [400, 401, 429, 500, 529]) func httpErrorsFallBack(status: Int) async {
        #expect(await polish(.reply(status, #"{"type":"error"}"#)) == PolishResult(text: raw, error: .http(status)))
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
        _ = await Polisher(configuration: configuration).polish(raw, style: .veryCasual, apiKey: "test-key")
        let sent = String(decoding: try #require(StubAPI.body), as: UTF8.self)
        #expect(sent.contains("very casual message"))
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
        #expect(await polisher.transform(raw, with: transform, apiKey: "test-key") == PolishResult(text: raw, error: .http(529)))
    }

    @Test func sonnetRequestLeavesThinkingOnAndUsageIsReported() async throws {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [StubAPI.self]
        let reported = Mutex<[TokenUsage]>([])
        let polisher = Polisher(configuration: configuration, onUsage: { usage in reported.withLock { $0.append(usage) } })
        StubAPI.response = reply("Let's meet Wednesday.")
        _ = await polisher.polish(raw, model: .sonnet, apiKey: "test-key")
        let sent = try #require(StubAPI.body)
        let body = try #require(try JSONSerialization.jsonObject(with: sent) as? [String: Any])
        #expect(body["model"] as? String == "claude-sonnet-5-6")
        #expect(body["thinking"] == nil)
        // An unusable reply still costs money.
        StubAPI.response = reply("", stop: "refusal")
        _ = await polisher.polish(raw, apiKey: "test-key")
        #expect(reported.withLock { $0 } == [TokenUsage(model: .sonnet, input: 900, output: 20),
                                            TokenUsage(model: .haiku, input: 900, output: 20)])
    }

    /// Talks to the real API with a made-up key.
    @Test func realServerRejectingTheKeyFallsBack() async {
        let result = await Polisher().polish(raw, apiKey: "sk-ant-not-a-real-key")
        #expect(result == PolishResult(text: raw, error: .http(401)))
    }
}

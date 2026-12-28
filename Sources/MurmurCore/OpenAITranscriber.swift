import AVFAudio
import Foundation

/// What was heard, and why OpenAI couldn't be used if Apple's recognition had to step in.
public struct Heard: Equatable, Sendable {
    public let text: String
    public let problem: PolishError?
    public let byOpenAI: Bool

    public init(text: String, problem: PolishError? = nil, byOpenAI: Bool = false) {
        self.text = text
        self.problem = problem
        self.byOpenAI = byOpenAI
    }
}

/// Speech to text with OpenAI's gpt-transcribe. The recording is sent once it's complete.
public struct OpenAITranscriber: Sendable {
    static let endpoint = URL(string: "https://api.openai.com/v1/audio/transcriptions")!
    public static let model = "gpt-transcribe"
    /// US dollars per minute, from developers.openai.com/api/docs/pricing (December 2026).
    public static let pricePerMinute = 0.0045

    private let session: URLSession
    private let timeout: Duration?
    private let onUsage: @Sendable (Double) -> Void

    /// - Parameters:
    ///   - timeout: Overrides the length-based time limit (used by tests).
    ///   - onUsage: Called with the seconds of speech in every answered request, which are what it costs.
    public init(
        configuration: URLSessionConfiguration = .ephemeral, timeout: Duration? = nil,
        onUsage: @escaping @Sendable (Double) -> Void = { _ in }
    ) {
        configuration.urlCache = nil
        session = URLSession(configuration: configuration)
        self.timeout = timeout
        self.onUsage = onUsage
    }

    /// Collects the audio, sends it, and falls back to Apple's recognition if that fails.
    /// - Parameter languages: The one being spoken first, then others that may be mixed in.
    public func transcribe(
        _ audio: AsyncStream<AVReadOnlyAudioPCMBuffer>, languages: [Language], words: [String], apiKey: String?,
        fallback: @Sendable (AsyncStream<AVReadOnlyAudioPCMBuffer>) async throws -> String
    ) async throws -> Heard {
        var recording = SpeechRecording()
        for await buffer in audio { try recording.add(AVAudioPCMBuffer(copying: buffer)) }
        try recording.finish()
        try Task.checkCancellation()
        // Speech models tend to make up words for silence.
        guard !recording.isSilent else { return Heard(text: "") }
        do {
            return Heard(text: try await send(recording, languages: languages, words: words, apiKey: apiKey), byOpenAI: true)
        } catch {
            try Task.checkCancellation()
            return Heard(text: try await fallback(recording.stream()), problem: error as? PolishError ?? .offline)
        }
    }

    private func send(_ recording: SpeechRecording, languages: [Language], words: [String], apiKey: String?) async throws -> String {
        guard let apiKey, !apiKey.isEmpty else { throw PolishError.noKey }
        let boundary = "murmur-\(UUID().uuidString)"
        var request = URLRequest(url: Self.endpoint)
        request.httpMethod = "POST"
        request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        request.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        request.httpBody = Self.form(wav: recording.wav, languages: languages, words: words, boundary: boundary)
        request.timeoutInterval = 120

        // Time to upload and to listen: 10 s, plus 1 s per 5 seconds of speech, at most 60 s.
        let limit = Duration.seconds(min(60, 10 + recording.seconds / 5))
        let (data, response) = try await session.data(for: request, limit: timeout ?? limit)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard status == 200 else { throw PolishError(openAIStatus: status, body: data) }
        onUsage(recording.seconds)
        struct Reply: Decodable { let text: String }
        guard let reply = try? JSONDecoder().decode(Reply.self, from: data) else { throw PolishError.unusableReply }
        return reply.text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func form(wav: Data, languages: [Language], words: [String], boundary: String) -> Data {
        var body = Data()
        func add(_ name: String, _ value: String) {
            body.append(Data("--\(boundary)\r\nContent-Disposition: form-data; name=\"\(name)\"\r\n\r\n\(value)\r\n".utf8))
        }
        add("model", Self.model)
        add("response_format", "json")
        var codes: [String] = []
        for language in languages {
            // OpenAI knows Norwegian only by its general code.
            let code = language.code == "nb" ? "no" : language.code
            if !codes.contains(code) { codes.append(code) }
        }
        for code in codes { add("languages[]", code) }
        // One keyword with any of these characters makes the API reject the whole request.
        for word in words.prefix(100) where !word.isEmpty && !word.contains(where: { "<>".contains($0) || $0.isNewline }) {
            add("keywords[]", word)
        }
        body.append(Data("--\(boundary)\r\nContent-Disposition: form-data; name=\"file\"; filename=\"speech.wav\"\r\nContent-Type: audio/wav\r\n\r\n".utf8))
        body.append(wav)
        body.append(Data("\r\n--\(boundary)--\r\n".utf8))
        return body
    }
}

/// A recording as 16 kHz mono, 16 bit. Ten minutes take 19 MB, below OpenAI's limit of 25 MB. Kept in memory only.
struct SpeechRecording {
    private static let rate = 16_000
    private static let format = AVAudioFormat(
        commonFormat: .pcmFormatInt16, sampleRate: Double(rate), channels: 1, interleaved: true)!

    private(set) var samples: [Int16] = []
    private var converter: AVAudioConverter?

    var seconds: Double { Double(samples.count) / Double(Self.rate) }

    /// Even quiet speech peaks well above this, 0.3% of full scale.
    var isSilent: Bool { !samples.contains { $0.magnitude > 100 } }

    mutating func add(_ buffer: AVAudioPCMBuffer) throws {
        // The format can change midway, e.g. when headphones connect.
        if converter?.inputFormat != buffer.format {
            try finish()
            converter = AVAudioConverter(from: buffer.format, to: Self.format)
            // Built-in microphones can have several channels; the first is enough.
            if buffer.format.channelCount > 1 { converter?.channelMap = [0] }
        }
        try convert(buffer)
    }

    /// Gets the last samples out of the converter.
    mutating func finish() throws {
        guard converter != nil else { return }
        try convert(nil)
        converter = nil
    }

    private mutating func convert(_ buffer: AVAudioPCMBuffer?) throws {
        guard let converter else { throw PolishError.unusableReply }
        let ratio = Self.format.sampleRate / converter.inputFormat.sampleRate
        let capacity = AVAudioFrameCount(Double(buffer?.frameLength ?? 0) * ratio) + 1024
        nonisolated(unsafe) var next = buffer
        let isLast = buffer == nil
        while true {
            guard let output = AVAudioPCMBuffer(pcmFormat: Self.format, frameCapacity: capacity) else { return }
            var error: NSError?
            let status = converter.convert(to: output, error: &error) { _, status in
                guard let input = next else {
                    status.pointee = isLast ? .endOfStream : .noDataNow
                    return nil
                }
                next = nil
                status.pointee = .haveData
                return input
            }
            if let error { throw error }
            if let data = output.int16ChannelData?[0] {
                samples.append(contentsOf: UnsafeBufferPointer(start: data, count: Int(output.frameLength)))
            }
            guard status == .haveData, output.frameLength > 0 else { return }
        }
    }

    var wav: Data {
        let size = samples.count * 2
        var data = Data(capacity: 44 + size)
        func add(_ text: String) { data.append(Data(text.utf8)) }
        func add<T: FixedWidthInteger>(_ value: T) { withUnsafeBytes(of: value.littleEndian) { data.append(contentsOf: $0) } }
        add("RIFF"); add(UInt32(36 + size)); add("WAVE")
        add("fmt "); add(UInt32(16)); add(UInt16(1)); add(UInt16(1))
        add(UInt32(Self.rate)); add(UInt32(Self.rate * 2)); add(UInt16(2)); add(UInt16(16))
        add("data"); add(UInt32(size))
        // Macs are little-endian, like WAV.
        samples.withUnsafeBytes { data.append(contentsOf: $0) }
        return data
    }

    /// The recording again, in one-second pieces.
    func stream() -> AsyncStream<AVReadOnlyAudioPCMBuffer> {
        let (stream, continuation) = AsyncStream<AVReadOnlyAudioPCMBuffer>.makeStream()
        for start in Swift.stride(from: 0, to: samples.count, by: Self.rate) {
            let piece = samples[start..<min(start + Self.rate, samples.count)]
            guard let buffer = AVAudioPCMBuffer(pcmFormat: Self.format, frameCapacity: AVAudioFrameCount(piece.count)),
                  let target = buffer.int16ChannelData?[0] else { continue }
            for (offset, sample) in piece.enumerated() { target[offset] = sample }
            buffer.frameLength = AVAudioFrameCount(piece.count)
            continuation.yield(AVReadOnlyAudioPCMBuffer(copying: buffer))
        }
        continuation.finish()
        return stream
    }
}

extension URLSession {
    /// Fetches with a limit on the whole request, and reports problems as `PolishError`.
    func data(for request: URLRequest, limit: Duration) async throws -> (Data, URLResponse) {
        try await withThrowingTaskGroup(of: (Data, URLResponse).self) { group in
            group.addTask { try await self.data(for: request) }
            group.addTask {
                try await Task.sleep(for: limit)
                throw PolishError.timedOut
            }
            defer { group.cancelAll() }
            return try await group.next()!
        }
    }
}

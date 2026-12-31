import AVFAudio

/// A piece of recorded audio that can be handed between threads.
/// Safe because it holds its own copy, which nobody changes. macOS 27 has a type for this, macOS 26 doesn't.
public struct AudioPiece: @unchecked Sendable {
    let buffer: AVAudioPCMBuffer

    public init(copying buffer: AVAudioPCMBuffer) {
        self.buffer = buffer.copy() as! AVAudioPCMBuffer
    }

    @available(macOS 27, *)
    public init(copying buffer: AVReadOnlyAudioPCMBuffer) {
        self.buffer = AVAudioPCMBuffer(copying: buffer)
    }
}

/// Converts audio piece by piece into one format.
struct AudioFormatConverter {
    let format: AVAudioFormat
    private var converter: AVAudioConverter?

    init(to format: AVAudioFormat) { self.format = format }

    mutating func add(_ buffer: AVAudioPCMBuffer) throws -> [AVAudioPCMBuffer] {
        var output: [AVAudioPCMBuffer] = []
        // The format can change midway, e.g. when headphones connect.
        if converter?.inputFormat != buffer.format {
            output = try finish()
            converter = AVAudioConverter(from: buffer.format, to: format)
            // Built-in microphones can have several channels; the first is enough.
            if buffer.format.channelCount > 1 { converter?.channelMap = [0] }
        }
        return try output + convert(buffer)
    }

    /// Gets the last samples out of the converter.
    mutating func finish() throws -> [AVAudioPCMBuffer] {
        guard converter != nil else { return [] }
        defer { converter = nil }
        return try convert(nil)
    }

    private func convert(_ buffer: AVAudioPCMBuffer?) throws -> [AVAudioPCMBuffer] {
        guard let converter else { throw PolishError.unusableReply }
        let ratio = format.sampleRate / converter.inputFormat.sampleRate
        let capacity = AVAudioFrameCount(Double(buffer?.frameLength ?? 0) * ratio) + 1024
        nonisolated(unsafe) var next = buffer
        let isLast = buffer == nil
        var pieces: [AVAudioPCMBuffer] = []
        while let output = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: capacity) {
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
            if output.frameLength > 0 { pieces.append(output) }
            guard status == .haveData, output.frameLength > 0 else { break }
        }
        return pieces
    }
}

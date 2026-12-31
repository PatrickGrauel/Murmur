import AVFAudio
import Testing
@testable import MurmurCore

struct AudioTests {
    private func buffer(_ rate: Double, channels: AVAudioChannelCount = 1, frames: AVAudioFrameCount) -> AVAudioPCMBuffer {
        let format = AVAudioFormat(standardFormatWithSampleRate: rate, channels: channels)!
        let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames)!
        buffer.frameLength = frames
        for frame in 0..<Int(frames) { buffer.floatChannelData![0][frame] = 0.5 }
        return buffer
    }

    /// The system reuses a microphone buffer once it was handed over.
    @Test func aPieceKeepsItsOwnSamples() {
        let source = buffer(48_000, frames: 480)
        let piece = AudioPiece(copying: source)
        source.floatChannelData![0][100] = -1
        #expect(piece.buffer.frameLength == 480 && piece.buffer.floatChannelData![0][100] == 0.5)
    }

    /// Like headphones connecting in the middle of a dictation.
    @Test func nothingIsLostWhenTheFormatChanges() throws {
        var converter = AudioFormatConverter(to: AVAudioFormat(commonFormat: .pcmFormatInt16, sampleRate: 16_000, channels: 1, interleaved: true)!)
        var pieces: [AVAudioPCMBuffer] = []
        for _ in 0..<10 { pieces += try converter.add(buffer(48_000, channels: 2, frames: 4800)) }
        for _ in 0..<10 { pieces += try converter.add(buffer(24_000, frames: 2400)) }
        pieces += try converter.finish()
        let seconds = Double(pieces.map { Int($0.frameLength) }.reduce(0, +)) / 16_000
        #expect(abs(seconds - 2) < 0.02)
        #expect(pieces.allSatisfy { $0.format.sampleRate == 16_000 && $0.frameLength > 0 })
    }
}

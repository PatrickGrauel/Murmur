import AVFAudio
import Testing
@testable import MurmurCore

struct LevelMeterTests {
    private func tone(_ amplitude: Float) -> AVAudioPCMBuffer {
        let buffer = AVAudioPCMBuffer(
            pcmFormat: AVAudioFormat(standardFormatWithSampleRate: 48_000, channels: 1)!, frameCapacity: 4800)!
        buffer.frameLength = 4800
        for frame in 0..<4800 { buffer.floatChannelData![0][frame] = amplitude * sin(Float(frame) * 0.05) }
        return buffer
    }

    @Test func louderSoundGivesHigherLevels() {
        let silent = LevelMeter.levels(of: tone(0)), quiet = LevelMeter.levels(of: tone(0.02)), loud = LevelMeter.levels(of: tone(0.5))
        #expect(silent == [0, 0, 0, 0, 0])
        #expect(quiet[2] > 0.05 && quiet[2] < loud[2])
        #expect(loud[2] <= 1)
    }

    @Test func levelsPlayBackInOrderAndSettle() {
        let meter = LevelMeter()
        #expect(meter.level(at: 100) == 0)
        meter.add([0, 1, 0.5], at: 100)
        #expect(abs(meter.level(at: 100.01) - 0.5) < 0.01)
        #expect(abs(meter.level(at: 100.02) - 1) < 0.01)
        #expect(meter.level(at: 100.06) == 0.5)
        #expect(meter.level(at: 101) == 0)
    }
}

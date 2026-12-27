import AVFAudio
import Foundation
import Synchronization

/// Recent loudness of the microphone, written by the audio thread and read by the animation.
public final class LevelMeter: Sendable {
    private struct Sample { let time: TimeInterval, level: Double }

    /// Audio arrives in 100 ms pieces; finer slices keep the animation fluid.
    private static let slice = 0.02
    private let samples = Mutex<[Sample]>([])

    public init() {}

    public func add(_ buffer: AVReadOnlyAudioPCMBuffer) {
        add(Self.levels(of: AVAudioPCMBuffer(copying: buffer)), at: ProcessInfo.processInfo.systemUptime)
    }

    /// Schedules the slices one after another from `time`, so they play back as they were spoken.
    func add(_ levels: [Double], at time: TimeInterval) {
        samples.withLock { samples in
            samples.removeAll { $0.time < time - 1 }
            let start = max(time, (samples.last?.time ?? 0) + Self.slice)
            for (index, level) in levels.enumerated() {
                samples.append(Sample(time: start + Double(index) * Self.slice, level: level))
            }
        }
    }

    /// Loudness from 0 (silence) to 1 (loud speech) at a moment in system uptime.
    public func level(at time: TimeInterval) -> Double {
        samples.withLock { samples in
            guard let next = samples.firstIndex(where: { $0.time >= time }) else {
                // Nothing new: hold the last value briefly, then settle.
                guard let last = samples.last, time - last.time < 0.1 else { return 0 }
                return last.level
            }
            guard next > 0 else { return 0 }
            let before = samples[next - 1], after = samples[next]
            let progress = (time - before.time) / (after.time - before.time)
            return before.level + (after.level - before.level) * progress
        }
    }

    static func levels(of buffer: AVAudioPCMBuffer) -> [Double] {
        guard let channel = buffer.floatChannelData?[0] else { return [] }
        let samples = UnsafeBufferPointer(start: channel, count: Int(buffer.frameLength))
        let size = max(1, Int(buffer.format.sampleRate * slice))
        return stride(from: 0, to: samples.count - size + 1, by: size).map { start in
            var sum: Float = 0
            for sample in samples[start..<(start + size)] { sum += sample * sample }
            let decibels = 10 * log10(Double(sum) / Double(size) + 1e-10)
            // Speech at a Mac's microphone sits roughly between -50 and -14 dB.
            // The curve keeps ordinary speech off the ceiling, so syllables stay visible.
            return pow(min(1, max(0, (decibels + 50) / 36)), 1.7)
        }
    }
}

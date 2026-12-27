import AVFAudio
import MurmurCore

/// Captures the microphone into memory. Nothing is written to disk.
@MainActor
final class Recorder {
    private let engine = AVAudioEngine()
    private let continuation: AsyncStream<AVReadOnlyAudioPCMBuffer>.Continuation
    private var observer: (any NSObjectProtocol)?

    let audio: AsyncStream<AVReadOnlyAudioPCMBuffer>
    let meter = LevelMeter()

    init() {
        (audio, continuation) = AsyncStream<AVReadOnlyAudioPCMBuffer>.makeStream()
    }

    func start() throws {
        // The engine stops itself when the input device changes, e.g. when headphones connect.
        observer = NotificationCenter.default.addObserver(
            forName: .AVAudioEngineConfigurationChange, object: engine, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { try? self?.run() }
        }
        do { try run() } catch {
            stop()
            throw error
        }
    }

    func stop() {
        if let observer { NotificationCenter.default.removeObserver(observer) }
        observer = nil
        engine.inputNode.removeTap(onBus: 0)
        engine.stop()
        continuation.finish()
    }

    private func run() throws {
        let input = engine.inputNode
        input.removeTap(onBus: 0)
        let format = input.outputFormat(forBus: 0)
        guard format.sampleRate > 0, format.channelCount > 0 else { throw RecorderError.noMicrophone }
        // 100 ms, the shortest buffer the system supports.
        try input.installAudioTap(
            onBus: 0, bufferSize: AVAudioFrameCount(format.sampleRate / 10), format: format
        ) { [continuation, meter] buffer, _ in
            meter.add(buffer)
            continuation.yield(buffer)
        }
        engine.prepare()
        try engine.start()
    }
}

enum RecorderError: LocalizedError {
    case noMicrophone

    var errorDescription: String? { "No microphone found" }
}

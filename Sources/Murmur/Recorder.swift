import AVFAudio
import MurmurCore

/// Captures the microphone into memory. Nothing is written to disk.
@MainActor
final class Recorder {
    private let engine = AVAudioEngine()
    private let continuation: AsyncStream<AudioPiece>.Continuation
    private var observer: (any NSObjectProtocol)?

    let audio: AsyncStream<AudioPiece>
    let meter = LevelMeter()

    init() {
        (audio, continuation) = AsyncStream<AudioPiece>.makeStream()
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
        let size = AVAudioFrameCount(format.sampleRate / 10)
        let receive: @Sendable (AudioPiece) -> Void = { [continuation, meter] piece in
            meter.add(piece)
            continuation.yield(piece)
        }
        if #available(macOS 27, *) {
            try input.installAudioTap(onBus: 0, bufferSize: size, format: format) { buffer, _ in receive(AudioPiece(copying: buffer)) }
        } else {
            // Called on an audio thread, so it must not inherit the main actor.
            input.installTap(onBus: 0, bufferSize: size, format: format) { @Sendable buffer, _ in receive(AudioPiece(copying: buffer)) }
        }
        engine.prepare()
        try engine.start()
    }
}

enum RecorderError: LocalizedError {
    case noMicrophone

    var errorDescription: String? { "No microphone found" }
}

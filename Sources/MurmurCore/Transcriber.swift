import AVFAudio
import Foundation
import Speech

public enum TranscriptionError: LocalizedError {
    case unsupportedLanguage(String)

    public var errorDescription: String? {
        switch self {
        case .unsupportedLanguage(let name): "\(name) speech recognition isn't available on this Mac"
        }
    }
}

/// On-device speech to text with Apple's SpeechAnalyzer.
public enum Transcriber {
    /// macOS lets an app keep this many speech models at a time.
    public static var maximumLanguages: Int { AssetInventory.maximumReservedLocales }

    /// Every language this Mac can transcribe, sorted by name.
    public static func supportedLanguages() async -> [Language] {
        await SpeechTranscriber.supportedLocales
            .map { Language(rawValue: $0.identifier(.bcp47)) }
            .filter { $0.code != "mul" }
            .sorted { $0.fullName < $1.fullName }
    }

    /// Gives up a language's model, so macOS can remove it and another one fits.
    public static func release(_ language: Language) async {
        for locale in await AssetInventory.reservedLocales where locale.identifier(.bcp47) == language.rawValue {
            await AssetInventory.release(reservedLocale: locale)
        }
    }

    /// Whether the language model still has to be downloaded.
    public static func needsDownload(_ language: Language) async throws -> Bool {
        await AssetInventory.status(forModules: [try await module(for: language)]) != .installed
    }

    /// Downloads the language model if it's missing.
    public static func prepare(_ language: Language) async throws {
        try await install([try await module(for: language)])
    }

    /// Transcribes audio while it arrives and returns the text once the stream ends.
    /// Cancelling the surrounding task stops the analysis and throws.
    public static func transcribe(
        _ audio: AsyncStream<AVReadOnlyAudioPCMBuffer>, language: Language
    ) async throws -> String {
        let transcriber = try await module(for: language)
        try await install([transcriber])

        // "Lingering" keeps the model warm between dictations but lets the system
        // reclaim the memory after a while.
        let analyzer = SpeechAnalyzer(
            modules: [transcriber],
            options: .init(priority: .userInitiated, modelRetention: .lingering))
        let (inputs, continuation) = AsyncStream<AnalyzerInput>.makeStream()

        async let transcript = collect(transcriber)
        do {
            try await analyzer.start(inputSequence: inputs)

            var converter: AnalyzerInputConverter?
            var format: AVAudioFormat?
            for await buffer in audio {
                // The format can change midway, e.g. when headphones connect.
                if converter == nil || buffer.format != format {
                    for input in try converter?.flush() ?? [] { continuation.yield(input) }
                    converter = try await .converter(compatibleWith: [transcriber])
                    format = buffer.format
                }
                for input in try converter?.convert(AVAudioPCMBuffer(copying: buffer), at: nil) ?? [] { continuation.yield(input) }
            }
            try Task.checkCancellation()
            // Without any input the analyzer would wait for some forever.
            guard converter != nil else {
                continuation.finish()
                await analyzer.cancelAndFinishNow()
                return ""
            }
            for input in try converter?.flush() ?? [] { continuation.yield(input) }
            continuation.finish()
            try await analyzer.finalizeAndFinishThroughEndOfInput()
        } catch {
            continuation.finish()
            await analyzer.cancelAndFinishNow()
            throw error
        }
        return try await transcript
    }

    private static func collect(_ transcriber: SpeechTranscriber) async throws -> String {
        var text = ""
        for try await result in transcriber.results where result.isFinal {
            text += String(result.text.characters)
        }
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func module(for language: Language) async throws -> SpeechTranscriber {
        guard SpeechTranscriber.isAvailable,
              let locale = await SpeechTranscriber.supportedLocale(equivalentTo: Locale(identifier: language.rawValue))
        else { throw TranscriptionError.unsupportedLanguage(language.name) }
        return SpeechTranscriber(locale: locale, transcriptionOptions: [], reportingOptions: [], attributeOptions: [])
    }

    private static func install(_ modules: [any SpeechModule]) async throws {
        if let request = try await AssetInventory.assetInstallationRequest(supporting: modules) {
            try await request.downloadAndInstall()
        }
    }
}

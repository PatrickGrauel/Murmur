import Foundation
import Testing
@testable import MurmurCore

struct TextRecognizerTests {
    @Test func readsLinesInOrder() async throws {
        let text = try await TextRecognizer.text(
            in: picture("The quick brown fox\njumps over the lazy dog"), languages: [.english, .german])
        #expect(text == "The quick brown fox\njumps over the lazy dog")
    }

    @Test func readsGerman() async throws {
        let text = try await TextRecognizer.text(in: picture("Schöne Grüße aus München"), languages: [.english, .german])
        #expect(text == "Schöne Grüße aus München")
    }

    @Test func unsupportedLanguageStillReads() async throws {
        let text = try await TextRecognizer.text(in: picture("Hello world"), languages: [Language(rawValue: "xx-XX")])
        #expect(text == "Hello world")
    }

    @Test func emptyPictureHasNoText() async throws {
        #expect(try await TextRecognizer.text(in: picture(""), languages: [.english]).isEmpty)
    }

    private func picture(_ text: String) throws -> Data {
        try #require(TextRecognizer.picture(of: text, size: CGSize(width: 900, height: 220)))
    }
}

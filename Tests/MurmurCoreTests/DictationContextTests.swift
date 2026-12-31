import Foundation
import Testing
@testable import MurmurCore

struct DictationContextTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    @Test func keepsTheLastThreePerApp() {
        var recent = RecentDictations()
        recent.add("Mail", app: "mail", provider: .anthropic, at: now)
        for text in ["one", "two", "three", "four"] { recent.add(text, app: "chat", provider: .anthropic, at: now) }
        #expect(recent.texts(for: "chat", provider: .anthropic, at: now) == ["two", "three", "four"])
        #expect(recent.texts(for: "mail", provider: .anthropic, at: now) == ["Mail"])
        #expect(recent.texts(for: nil, provider: .anthropic, at: now) == [])
    }

    @Test func neverCrossesProviders() {
        var recent = RecentDictations()
        recent.add("Secret", app: "chat", provider: .anthropic, at: now)
        #expect(recent.texts(for: "chat", provider: .openAI, at: now) == [])
    }

    @Test func forgetsAfterTenMinutes() {
        var recent = RecentDictations()
        recent.add("Old", app: "chat", provider: .openAI, at: now)
        #expect(recent.texts(for: "chat", provider: .openAI, at: now + 600) == ["Old"])
        #expect(recent.texts(for: "chat", provider: .openAI, at: now + 601) == [])
    }

    @Test func longTextsKeepTheirEndOnOneLine() {
        var recent = RecentDictations()
        recent.add(String(repeating: "a", count: 400) + "\nend", app: "chat", provider: .openAI, at: now)
        let text = recent.texts(for: "chat", provider: .openAI, at: now)[0]
        #expect(text.count == 301 && text.hasPrefix("…") && text.hasSuffix("a end"))
    }

    @Test func emptyContextAddsNothing() {
        let context = DictationContext(app: " ")
        #expect(context.message.isEmpty && context.instructions.isEmpty)
    }
}

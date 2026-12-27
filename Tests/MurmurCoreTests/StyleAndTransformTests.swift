import Testing
@testable import MurmurCore

struct WritingContextTests {
    @Test func recognizesAppsAndWebsites() {
        #expect(WritingContext.of(bundleID: "net.whatsapp.WhatsApp") == .personal)
        #expect(WritingContext.of(bundleID: "com.apple.mail") == .email)
        #expect(WritingContext.of(bundleID: "com.apple.TextEdit") == .other)
        #expect(WritingContext.of(bundleID: nil) == .other)

        let chrome = "com.google.Chrome"
        #expect(WritingContext.of(bundleID: chrome, windowTitle: "Inbox (3) - me@example.com - Gmail - Google Chrome") == .email)
        #expect(WritingContext.of(bundleID: chrome, windowTitle: "(2) WhatsApp") == .personal)
        #expect(WritingContext.of(bundleID: chrome, windowTitle: "general (Channel) - Team - Slack") == .work)
        #expect(WritingContext.of(bundleID: chrome, windowTitle: "Why we left Slack - A blog") == .other)
        #expect(WritingContext.of(bundleID: "com.apple.TextEdit", windowTitle: "Gmail") == .other)
    }

    @Test func ownChoiceWins() {
        #expect(WritingContext.of(bundleID: "com.apple.mail", custom: ["com.apple.mail": .personal]) == .personal)
    }
}

struct TransformTests {
    @Test func newTransformsGetAFreeDigitThatTypesNoBrackets() {
        #expect(Transform.freeDigit(in: Transform.defaults) == 4)
        let four = Transform(name: "", summary: "", prompt: "", digit: 4)
        #expect(Transform.freeDigit(in: Transform.defaults + [four]) == nil)
        #expect(Transform.freeDigit(in: []) == 1)
    }

    @Test func changesRebuildBothTexts() {
        let change = TextChange(title: "", before: "um let's meet Tuesday\nno Wednesday", after: "Let's meet\nWednesday.")
        var before = "", after = ""
        for piece in change.pieces {
            switch piece {
            case .same(let text): before += text; after += text
            case .removed(let text): before += text
            case .added(let text): after += text
            }
        }
        #expect(before == change.before)
        #expect(after == change.after)
        #expect(change.pieces.contains(.same("meet")))
        #expect(TextChange(title: "", before: "a b", after: "a b").pieces == [.same("a"), .same(" "), .same("b")])
    }
}

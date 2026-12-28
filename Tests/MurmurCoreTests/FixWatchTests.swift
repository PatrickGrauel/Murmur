import AppKit
import Testing
@testable import MurmurCore

@MainActor
struct FixWatchTests {
    /// The real spelling dictionary, as in the app.
    private func watch(_ field: String, dictated: [String]? = nil, dictionary: [DictionaryEntry] = [],
                       declined: Set<String> = [], language: String = "en") -> FixWatch? {
        FixWatch(field: field, dictated: dictated ?? [field], dictionary: dictionary, declined: declined) {
            NSSpellChecker.shared.checkSpelling(
                of: $0, startingAt: 0, language: language, wrap: false, inSpellDocumentWithTag: 0, wordCount: nil).length == 0
        }
    }

    /// What's offered if the field changes once and then stays like that.
    private func fix(_ before: String, _ after: String, dictated: [String]? = nil, dictionary: [DictionaryEntry] = [],
                     declined: Set<String> = [], language: String = "en") -> Fix? {
        var watch = watch(before, dictated: dictated, dictionary: dictionary, declined: declined, language: language)
        return watch?.see(after, at: 0) ?? watch?.see(after, at: 1) ?? watch?.see(after, at: 2)
    }

    @Test(arguments: [
        ("Ask Akun to call me.", "Ask Agung to call me.", "Akun", "Agung"),
        ("Can you ask a gung to call?", "Can you ask Agung to call?", "a gung", "Agung"),
        ("I met Keted.", "I met Ketut.", "Keted", "Ketut"),
        ("Dinner in Kangoo tonight", "Dinner in Canggu tonight", "Kangoo", "Canggu"),
        ("Tell Wine about it", "Tell Wayan about it", "Wine", "Wayan"),
        ("And Naoman too", "And Nyoman too", "Naoman", "Nyoman"),
        ("I asked cloud about it", "I asked Claude about it", "cloud", "Claude"),
        ("Akun's villa is nice", "Agung's villa is nice", "Akun", "Agung"),
        // Typing on behind the corrected word.
        ("I met Akun", "I met Agung yesterday at the beach", "Akun", "Agung"),
    ]) func noticesCorrectedNames(before: String, after: String, heard: String, word: String) {
        #expect(fix(before, after) == Fix(heard: heard, word: word))
    }

    @Test(arguments: [
        ("That was a great idea", "That was a good idea"),
        ("Let's meet on Monday", "Let's meet on Friday"),
        ("I will send the invoice", "I will send the invoices"),
        ("We went their", "We went there"),
        ("ask murmur", "ask Murmur"),
        ("Call me later", "Call me later, Agung"),
        ("Great is here", "Grate is here"),
        ("Hello world", ""),
        ("Pay 15 euros", "Pay 50 euros"),
        ("Please write to Akun about the new villa", "Something else entirely, with other words"),
    ]) func ignoresOtherEdits(before: String, after: String) {
        #expect(fix(before, after) == nil)
    }

    @Test func german() {
        #expect(fix("Ich habe Akun getroffen", "Ich habe Agung getroffen", language: "de") == Fix(heard: "Akun", word: "Agung"))
        #expect(fix("Ich schicke die Rechnung", "Ich schicke die Rechnungen", language: "de") == nil)
        #expect(fix("Das ist ein guter Plan", "Das ist ein schlechter Plan", language: "de") == nil)
    }

    @Test func onlyDictatedTextCounts() {
        let field = "Akun wrote this. Ask Keted now."
        #expect(fix(field, "Agung wrote this. Ask Keted now.", dictated: ["Ask Keted now."]) == nil)
        #expect(fix(field, "Akun wrote this. Ask Ketut now.", dictated: ["Ask Keted now."]) == Fix(heard: "Keted", word: "Ketut"))
        #expect(fix(field, "Agung wrote this. Ask Keted now.", dictated: ["Akun wrote this.", "Ask Keted now."])?.word == "Agung")
        #expect(watch("Something else", dictated: ["Ask Akun"]) == nil)
        #expect(watch("", dictated: [""]) == nil)
        // Rich text fields can change spaces and line breaks.
        #expect(watch("Hi\u{a0}Akun,\r\n\r\nthanks!", dictated: ["Hi Akun,\n\nthanks!"]) != nil)
    }

    @Test func leavesKnownAndDeclinedWordsAlone() {
        let (before, after) = ("Ask Akun to call", "Ask Agung to call")
        #expect(fix(before, after, declined: ["agung"]) == nil)
        #expect(fix(before, after, dictionary: [DictionaryEntry(word: "Agung", heardAs: ["akun"])]) == nil)
        #expect(fix(before, after, dictionary: [DictionaryEntry(word: "Agung", seenAs: ["Akun"])]) == nil)
        #expect(fix(before, after, dictionary: [DictionaryEntry(word: "Agung")]) != nil)
        // Undoing a replacement by Murmur.
        #expect(fix(after, before, dictionary: [DictionaryEntry(word: "Agung", heardAs: ["Akun"])]) == nil)
    }

    @Test func waitsUntilTypingIsFinished() {
        var watch = watch("Ask Akun and Keted")!
        #expect(watch.see("Ask Agu and Keted", at: 0) == nil)
        #expect(watch.see("Ask Agun and Keted", at: 1) == nil)
        #expect(watch.see("Ask Agung and Keted", at: 2) == nil)
        #expect(watch.see("Ask Agung and Keted", at: 3) == nil)
        #expect(watch.see("Ask Agung and Keted", at: 4) == Fix(heard: "Akun", word: "Agung"))
        // Offered once, then the next one.
        #expect(watch.see("Ask Agung and Keted", at: 9) == nil)
        #expect(watch.see("Ask Agung and Ketut", at: 10) == nil)
        #expect(watch.see("Ask Agung and Ketut", at: 12) == Fix(heard: "Keted", word: "Ketut"))
    }

    @Test func sendingTheMessageFinishesACorrection() {
        var sent = watch("Ask Akun to call")!
        _ = sent.see("Ask Agung to call", at: 0)
        _ = sent.see("Ask Agung to call", at: 0.5)
        #expect(sent.see("", at: 1) == Fix(heard: "Akun", word: "Agung"))

        var undone = watch("Ask Akun to call")!
        _ = undone.see("Ask Agung to call", at: 0)
        _ = undone.see("Ask Agung to call", at: 0.5)
        #expect(undone.see("Ask Akun to call", at: 1) == nil)
        #expect(undone.end() == nil)

        // Seen only once, so it may be half a word.
        var quick = watch("Ask Akun to call")!
        _ = quick.see("Ask Agun to call", at: 0)
        #expect(quick.see("", at: 0.5) == nil)
    }

    @Test func learningKeepsFixedSwapsApart() throws {
        var words = [DictionaryEntry(word: "Agung", heardAs: ["Akun"])]
        words.learn(Fix(heard: "akun", word: "Agung"))
        #expect(words[0].seenAs.isEmpty)
        words.learn(Fix(heard: "Wagung", word: "agung"))
        words.learn(Fix(heard: "Wine", word: "Wayan"))
        #expect(words.map(\.word) == ["Agung", "Wayan"])
        #expect(words[0].seenAs == ["Wagung"])
        #expect(words.corrected("Wine for Akun") == "Wine for Agung")
        #expect(words.instructions.contains("- Wayan (misheard before as: Wine)"))
        // A dictionary saved by the previous version.
        let old = Data(#"[{"id":"DE4BE027-DEFB-4C50-AAD4-922F6095D994","word":"Agung","heardAs":["Akun","a gung"]}]"#.utf8)
        #expect(try JSONDecoder().decode([DictionaryEntry].self, from: old)[0].heardAs == ["Akun", "a gung"])
        #expect(try JSONDecoder().decode([DictionaryEntry].self, from: JSONEncoder().encode(words)) == words)
    }
}

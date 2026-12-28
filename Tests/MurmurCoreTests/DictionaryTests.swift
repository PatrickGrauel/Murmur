import Testing
@testable import MurmurCore

struct DictionaryTests {
    let words = [DictionaryEntry(word: "Agung", heardAs: ["Akun", "a gung", "gung"]), DictionaryEntry(word: "Canggu", heardAs: ["Kangoo"])]

    @Test(arguments: [
        ("Ask Akun to call me.", "Ask Agung to call me."),
        ("akun's villa, near KANGOO", "Agung's villa, near Canggu"),
        ("Can you ask a gung to call?", "Can you ask Agung to call?"),
        ("Ask a  gung.", "Ask Agung."),
        ("Akunyili and Takun stay", "Akunyili and Takun stay"),
        ("A gang of kids 👨‍👩‍👧 saw Akun and Akun", "A gang of kids 👨‍👩‍👧 saw Agung and Agung"),
        ("", ""),
    ]) func replacesOnlyWholeMishearings(heard: String, expected: String) {
        #expect(words.corrected(heard) == expected)
    }

    @Test func replacementsAreLiteralAndNotReplacedAgain() {
        let odd = [DictionaryEntry(word: "$1\\B", heardAs: ["c++", "a.b"]), DictionaryEntry(word: "C++", heardAs: ["see plus"])]
        #expect(odd.corrected("see plus, axb, a.b") == "C++, axb, $1\\B")
        #expect([DictionaryEntry]().corrected("Akun") == "Akun")
        #expect([DictionaryEntry(word: "Ketut")].corrected("Keted") == "Keted")
        #expect([DictionaryEntry(word: "Jörg", heardAs: ["Görg"])].corrected("GÖRG kommt") == "Jörg kommt")
    }

    @Test func readsTheListOfMishearings() {
        #expect(DictionaryEntry.mishearings(from: " Akun,, a   gung,Akun, Agung ", of: "Agung") == ["Akun", "a gung"])
    }

    @Test func claudeGetsTheWords() {
        #expect([DictionaryEntry]().instructions.isEmpty)
        #expect(words.instructions.contains("- Agung (misheard before as: Akun, a gung, gung)"))
    }
}

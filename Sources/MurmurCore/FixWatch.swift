import Foundation

/// A word the user corrected by typing.
public struct Fix: Equatable, Sendable {
    public let heard: String
    public let word: String

    public init(heard: String, word: String) {
        self.heard = heard
        self.word = word
    }
}

/// Compares a text field with how it was right after pasting, and picks out corrections of misheard names.
/// Rewording, inflections and ordinary words are left out as far as that can be told.
public struct FixWatch {
    /// How long a correction has to stay unchanged. Until then the user may still be typing it.
    static let settling: TimeInterval = 2
    /// Bigger rewrites aren't corrections, and comparing them takes long.
    private static let maximumWords = 400

    private let original: [Token]
    private let dictated: [[String]]
    private let dictionary: [DictionaryEntry]
    private let declined: Set<String>
    private let isKnown: (String) -> Bool

    private var candidate: Fix?
    private var since: TimeInterval = 0
    private var isSteady = false
    private var lastCount = 0
    private var offered: [Fix] = []

    /// Nil if the field doesn't contain what was dictated last.
    /// - Parameters:
    ///   - dictated: The texts pasted into this field, the latest one last. Only edits to these count.
    ///   - declined: Lowercased words the user didn't want.
    ///   - isKnown: Whether a word, written exactly like this, is in the spelling dictionary.
    public init?(field: String, dictated: [String], dictionary: [DictionaryEntry], declined: Set<String>,
                 isKnown: @escaping (String) -> Bool) {
        original = Token.all(in: field)
        self.dictated = dictated.map { Token.all(in: $0).map(\.text) }
        self.dictionary = dictionary
        self.declined = declined
        self.isKnown = isKnown
        guard let latest = self.dictated.last, !latest.isEmpty, original.map(\.text).contains(latest) else { return nil }
    }

    /// Takes the field's current text and returns a correction once it looks finished.
    public mutating func see(_ field: String, at time: TimeInterval) -> Fix? {
        let current = Token.all(in: field)
        guard let found = find(in: current) else {
            // Sending a message empties the field, which finishes a correction. Undoing it doesn't.
            let finished = current.count * 2 < lastCount ? end() : nil
            candidate = nil
            isSteady = false
            return finished
        }
        lastCount = current.count
        if found != candidate {
            candidate = found
            since = time
            isSteady = false
            return nil
        }
        isSteady = true
        return time - since >= Self.settling ? end() : nil
    }

    /// The field is gone. Returns a correction that was only waiting to settle.
    public mutating func end() -> Fix? {
        guard isSteady, let fix = candidate else { return nil }
        offered.append(fix)
        candidate = nil
        isSteady = false
        return fix
    }

    // MARK: Finding corrections

    private func find(in current: [Token]) -> Fix? {
        var old = original[...], new = current[...]
        while let a = old.first, let b = new.first, a.text == b.text { old.removeFirst(); new.removeFirst() }
        while let a = old.last, let b = new.last, a.text == b.text { old.removeLast(); new.removeLast() }
        guard !old.isEmpty, !new.isEmpty, old.count <= Self.maximumWords, new.count <= Self.maximumWords else { return nil }

        let before = Array(old), after = Array(new)
        var removed = Set<Int>(), inserted = Set<Int>()
        for change in after.map(\.text).difference(from: before.map(\.text)) {
            switch change {
            case .remove(let offset, _, _): removed.insert(offset)
            case .insert(let offset, _, _): inserted.insert(offset)
            }
        }
        var i = 0, j = 0
        while i < before.count || j < after.count {
            let (startI, startJ) = (i, j)
            while removed.contains(i) || inserted.contains(j) {
                if removed.contains(i) { i += 1 } else { j += 1 }
            }
            if i > startI, j > startJ, let fix = fix(from: before[startI..<i], to: after[startJ..<j]) { return fix }
            if i == startI, j == startJ { i += 1; j += 1 }
        }
        return nil
    }

    /// One replaced stretch of text. New words typed right behind the corrected one belong to the same stretch.
    private func fix(from old: ArraySlice<Token>, to new: ArraySlice<Token>) -> Fix? {
        guard old.count <= 3, dictated.contains(where: { $0.contains(old.map(\.text)) }) else { return nil }
        let heard = phrase(old)
        let options = (1...min(3, new.count)).map { new.prefix($0) }
        guard let best = options.max(by: { Sound.similarity(heard, phrase($0)) < Sound.similarity(heard, phrase($1)) }) else { return nil }
        let word = phrase(best)
        let fix = Fix(heard: heard, word: word)
        guard Sound.similarity(heard, word) >= 0.65,
              heard.lowercased() != word.lowercased(),
              word.filter(\.isLetter).count >= 3,
              best.contains(where: { isName($0, insteadOf: heard) }),
              !offered.contains(fix), !declined.contains(word.lowercased()) else { return nil }
        for entry in dictionary {
            // Changing a dictionary word back, or something that's already known.
            if entry.word.lowercased() == heard.lowercased() { return nil }
            if entry.word.lowercased() == word.lowercased(),
               (entry.heardAs + entry.seenAs).contains(where: { $0.lowercased() == heard.lowercased() }) { return nil }
        }
        return fix
    }

    private func phrase(_ tokens: ArraySlice<Token>) -> String {
        let text = tokens.map(\.text).joined(separator: " ")
        for ending in ["'s", "’s"] where text.hasSuffix(ending) { return String(text.dropLast(2)) }
        return text
    }

    /// Names are capitalized or unknown to the spelling dictionary.
    private func isName(_ token: Token, insteadOf heard: String) -> Bool {
        let word = phrase([token])
        if !isKnown(word) { return true }
        // "Rechnung" to "Rechnungen" is grammar.
        let (a, b) = (word.lowercased(), heard.lowercased())
        if a.hasPrefix(b) || b.hasPrefix(a) { return false }
        guard word.contains(where: \.isUppercase) else { return false }
        return !token.startsSentence || !isKnown(word.lowercased())
    }
}

/// A word in a text field, without punctuation around it.
struct Token: Equatable {
    let text: String
    let startsSentence: Bool

    static func all(in text: String) -> [Token] {
        var tokens: [Token] = []
        var end = text.startIndex
        for match in text.matches(of: /[\p{L}\p{M}\p{N}]+(?:['’\-][\p{L}\p{M}\p{N}]+)*/) {
            let gap = text[end..<match.range.lowerBound]
            tokens.append(Token(text: String(match.output),
                                startsSentence: tokens.isEmpty || gap.contains { ".!?:\n".contains($0) }))
            end = match.range.upperBound
        }
        return tokens
    }
}

/// A rough comparison of how two words sound in English and German.
enum Sound {
    /// 1 for the same sound, 0 for nothing in common.
    static func similarity(_ a: String, _ b: String) -> Double {
        let a = letters(a), b = letters(b)
        guard !a.isEmpty, !b.isEmpty else { return 0 }
        var row = [0.0]
        for letter in b { row.append(row.last! + weight(letter)) }
        for x in a {
            var next = [row[0] + weight(x)]
            for (index, y) in b.enumerated() {
                next.append(min(row[index] + change(x, y), row[index + 1] + weight(x), next[index] + weight(y)))
            }
            row = next
        }
        return 1 - row.last! / Double(max(a.count, b.count))
    }

    private static let vowels: Set<Character> = ["a", "e", "i", "o", "u"]

    /// Vowels are misheard more easily than consonants.
    private static func weight(_ letter: Character) -> Double { vowels.contains(letter) ? 0.5 : 1 }

    private static func change(_ x: Character, _ y: Character) -> Double {
        if x == y { return 0 }
        if vowels.contains(x), vowels.contains(y) { return 0.5 }
        return Set([x, y]) == ["m", "n"] ? 0.5 : 1
    }

    /// Letters that sound alike become the same one, and doubled ones count once.
    private static func letters(_ word: String) -> [Character] {
        let plain = word.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
            .replacingOccurrences(of: "ph", with: "f")
        var result: [Character] = []
        for letter in plain where letter.isLetter || letter.isNumber {
            let sound: Character = switch letter {
            case "c", "g", "q": "k"
            case "b": "p"
            case "d": "t"
            case "v", "w": "f"
            case "z", "ß": "s"
            case "y", "j": "i"
            default: letter
            }
            if result.last != sound { result.append(sound) }
        }
        return result
    }
}

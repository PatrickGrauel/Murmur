import Foundation

/// A name or term that speech recognition gets wrong.
public struct DictionaryEntry: Identifiable, Codable, Equatable, Sendable {
    public var id: UUID
    public var word: String
    /// What speech recognition writes instead. Always replaced, with or without Claude.
    public var heardAs: [String]
    /// Mishearings learned from the user's edits. Only hints for Claude: one edit is too little to always replace a word.
    public var seenAs: [String]

    public init(id: UUID = UUID(), word: String, heardAs: [String] = [], seenAs: [String] = []) {
        self.id = id
        self.word = word
        self.heardAs = heardAs
        self.seenAs = seenAs
    }

    public init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        id = try values.decode(UUID.self, forKey: .id)
        word = try values.decode(String.self, forKey: .word)
        heardAs = try values.decode([String].self, forKey: .heardAs)
        // Missing in dictionaries saved before Murmur learned from edits.
        seenAs = try values.decodeIfPresent([String].self, forKey: .seenAs) ?? []
    }

    /// Splits "Akun, a gung" and drops blanks, repeats and the word itself.
    public static func mishearings(from list: String, of word: String) -> [String] {
        var seen: Set = [tidy(word)]
        return list.split(whereSeparator: { $0 == "," || $0.isNewline }).map { tidy(String($0)) }
            .filter { !$0.isEmpty && seen.insert($0).inserted }
    }

    /// One line without extra spaces.
    public static func tidy(_ text: String) -> String {
        text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }
}

extension [DictionaryEntry] {
    /// Remembers a correction the user agreed to.
    public mutating func learn(_ fix: Fix) {
        guard let index = firstIndex(where: { $0.word.lowercased() == fix.word.lowercased() }) else {
            return append(DictionaryEntry(word: fix.word, seenAs: [fix.heard]))
        }
        let known = self[index].heardAs + self[index].seenAs
        if !known.contains(where: { $0.lowercased() == fix.heard.lowercased() }) { self[index].seenAs.append(fix.heard) }
    }

    /// Replaces every listed mishearing. Only whole words count, so "Akun" leaves "Akunyili" alone.
    public func corrected(_ text: String) -> String {
        var words: [String: String] = [:]
        for entry in self {
            for heard in entry.heardAs where !heard.isEmpty { words[heard.lowercased()] = words[heard.lowercased()] ?? entry.word }
        }
        guard !words.isEmpty else { return text }
        // Longest first, so "a gung" wins over "gung". One pass, so a replacement is never replaced again.
        let choices = words.keys.sorted { ($0.count, $0) > ($1.count, $1) }
            .map { $0.split(separator: " ").map { NSRegularExpression.escapedPattern(for: String($0)) }.joined(separator: "\\s+") }
        guard let pattern = try? NSRegularExpression(
            pattern: "(?<![\\p{L}\\p{M}\\p{N}])(?:\(choices.joined(separator: "|")))(?![\\p{L}\\p{M}\\p{N}])",
            options: .caseInsensitive) else { return text }
        var result = text
        for match in pattern.matches(in: text, range: NSRange(text.startIndex..., in: text)).reversed() {
            guard let range = Range(match.range, in: text), let target = Range(match.range, in: result),
                  let word = words[DictionaryEntry.tidy(String(text[range])).lowercased()] else { continue }
            result.replaceSubrange(target, with: word)
        }
        return result
    }

    /// What Claude is told about the words. Empty without any.
    var instructions: String {
        guard !isEmpty else { return "" }
        let list = map { entry in
            let misheard = entry.heardAs + entry.seenAs
            return "- " + entry.word + (misheard.isEmpty ? "" : " (misheard before as: \(misheard.joined(separator: ", ")))")
        }
        return """


            The speaker uses the names and terms below, which speech recognition often gets wrong. Where a word, or a few \
            words together, sounds like one of them and the sentence makes clear that it's meant, write it with the \
            spelling below. If the transcript makes sense as it is, leave it alone. Never add one that wasn't said.
            \(list.joined(separator: "\n"))
            """
    }
}

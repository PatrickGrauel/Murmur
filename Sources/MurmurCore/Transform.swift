import Foundation

/// A saved instruction that rewrites selected text.
public struct Transform: Identifiable, Codable, Equatable, Sendable {
    public var id: UUID
    public var name: String
    public var summary: String
    public var prompt: String
    /// The digit pressed together with Option, if any.
    public var digit: Int?

    public init(id: UUID = UUID(), name: String, summary: String, prompt: String, digit: Int?) {
        self.id = id
        self.name = name
        self.summary = summary
        self.prompt = prompt
        self.digit = digit
    }

    // Fixed IDs, so that "auto apply" still points at the right one after a reset.
    public static let defaults = [
        Transform(
            id: UUID(uuidString: "00000000-0000-0000-0000-000000000001")!,
            name: "Polish", summary: "Improve clarity and conciseness",
            prompt: """
                Make the text clearer and more concise. Cut repetition and wordiness, and untangle long sentences. \
                Keep the meaning, every fact, the tone and roughly the same structure.
                """,
            digit: 1),
        Transform(
            id: UUID(uuidString: "00000000-0000-0000-0000-000000000002")!,
            name: "Prompt Engineer", summary: "Turn rough notes into a strong AI prompt",
            prompt: """
                Rewrite the text as a prompt for an AI assistant. State the goal first, then the context, the requirements \
                and what the result should look like, using short headings or lists only where they help. Use everything \
                the text says and invent nothing: where an important detail is missing, add a short placeholder in \
                [square brackets]. Keep a simple request short.
                """,
            digit: 2),
        Transform(
            id: UUID(uuidString: "00000000-0000-0000-0000-000000000003")!,
            name: "Grammar Ninja", summary: "Correct grammar and syntax, nothing else",
            prompt: """
                Correct grammar, spelling, punctuation and syntax. Change nothing that isn't wrong: keep the word choice, \
                tone, sentence order and formatting.
                """,
            digit: 3),
    ]

    /// Digits given to new transforms. On German keyboards Option with 5 to 9 types brackets and
    /// other symbols, so those are only used when picked by hand.
    public static func freeDigit(in transforms: [Transform]) -> Int? {
        (1...4).first { digit in !transforms.contains { $0.digit == digit } }
    }
}

/// What Claude changed, for showing it word by word.
public struct TextChange: Equatable, Sendable {
    public enum Piece: Equatable, Sendable { case same(String), removed(String), added(String) }

    public let title: String
    public let before: String
    public let after: String

    public init(title: String, before: String, after: String) {
        self.title = title
        self.before = before
        self.after = after
    }

    public var pieces: [Piece] {
        let old = Self.words(before), new = Self.words(after)
        let difference = new.difference(from: old)
        var removed = Set<Int>(), added = Set<Int>()
        for change in difference {
            switch change {
            case .remove(let offset, _, _): removed.insert(offset)
            case .insert(let offset, _, _): added.insert(offset)
            }
        }
        var pieces: [Piece] = [], i = 0, j = 0
        while i < old.count || j < new.count {
            if i < old.count, removed.contains(i) {
                pieces.append(.removed(old[i]))
                i += 1
            } else if j < new.count, added.contains(j) {
                pieces.append(.added(new[j]))
                j += 1
            } else {
                pieces.append(.same(new[j]))
                i += 1
                j += 1
            }
        }
        return pieces
    }

    /// Words and the whitespace between them, so line breaks survive.
    private static func words(_ text: String) -> [String] {
        text.matches(of: /\s+|\S+/).map { String($0.output) }
    }
}

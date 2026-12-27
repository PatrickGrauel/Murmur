import Foundation

public enum ClaudeModel: String, CaseIterable, Codable, Sendable {
    case haiku = "claude-haiku-5-5"
    case sonnet = "claude-sonnet-5-6"

    public var name: String { self == .haiku ? "Haiku" : "Sonnet" }

    /// US dollars, from platform.claude.com/docs/en/about-claude/pricing (December 2026).
    func cost(input: Int, output: Int) -> Double {
        let (inputPrice, outputPrice): (Double, Double) = switch self {
        case .haiku: input > 100_000 ? (0.5, 2.5) : (0.1, 0.5)
        case .sonnet: (2, 10)
        }
        return (Double(input) * inputPrice + Double(output) * outputPrice) / 1_000_000
    }
}

/// What one request to Claude used, as reported by the API.
public struct TokenUsage: Equatable, Sendable {
    public let model: ClaudeModel
    public let input: Int
    public let output: Int

    public init(model: ClaudeModel, input: Int, output: Int) {
        self.model = model
        self.input = input
        self.output = output
    }

    public var cost: Double { model.cost(input: input, output: output) }
}

/// Counts per day. Holds numbers only, never any text.
public struct UsageLog: Codable, Equatable, Sendable {
    public struct Totals: Codable, Equatable, Sendable {
        public var words = 0, dictations = 0, inputTokens = 0, outputTokens = 0, cost = 0.0

        static func + (a: Totals, b: Totals) -> Totals {
            Totals(words: a.words + b.words, dictations: a.dictations + b.dictations,
                   inputTokens: a.inputTokens + b.inputTokens, outputTokens: a.outputTokens + b.outputTokens,
                   cost: a.cost + b.cost)
        }
    }

    public enum Period: CaseIterable, Sendable {
        case day, week, month

        var component: Calendar.Component {
            switch self {
            case .day: .day
            case .week: .weekOfYear
            case .month: .month
            }
        }
    }

    /// Keyed by local date, like "2026-12-27".
    private var days: [String: Totals] = [:]

    public init() {}

    public mutating func addDictation(words: Int, at date: Date = .now, calendar: Calendar = .current) {
        days[Self.key(date, calendar), default: Totals()].words += words
        days[Self.key(date, calendar), default: Totals()].dictations += 1
    }

    public mutating func add(_ usage: TokenUsage, at date: Date = .now, calendar: Calendar = .current) {
        var day = days[Self.key(date, calendar)] ?? Totals()
        day.inputTokens += usage.input
        day.outputTokens += usage.output
        day.cost += usage.cost
        days[Self.key(date, calendar)] = day
    }

    public var total: Totals { days.values.reduce(Totals(), +) }

    /// Totals for the day, week or month that contains `date`.
    public func totals(_ period: Period, containing date: Date = .now, calendar: Calendar = .current) -> Totals {
        guard let interval = calendar.dateInterval(of: period.component, for: date) else { return Totals() }
        var sum = Totals(), day = interval.start
        while day < interval.end {
            sum = sum + (days[Self.key(day, calendar)] ?? Totals())
            guard let next = calendar.date(byAdding: .day, value: 1, to: day) else { break }
            day = next
        }
        return sum
    }

    /// The most recent periods, oldest first, including empty ones.
    public func history(_ period: Period, count: Int, until date: Date = .now, calendar: Calendar = .current) -> [(start: Date, totals: Totals)] {
        (0..<count).reversed().compactMap { offset in
            guard let moment = calendar.date(byAdding: period.component, value: -offset, to: date),
                  let start = calendar.dateInterval(of: period.component, for: moment)?.start else { return nil }
            return (start, totals(period, containing: moment, calendar: calendar))
        }
    }

    /// Counts words in any language, including ones written without spaces.
    public static func words(in text: String) -> Int {
        var count = 0
        text.enumerateSubstrings(in: text.startIndex..., options: [.byWords, .substringNotRequired]) { _, _, _, _ in count += 1 }
        return count
    }

    private static func key(_ date: Date, _ calendar: Calendar) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }
}

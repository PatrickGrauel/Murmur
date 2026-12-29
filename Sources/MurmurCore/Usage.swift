import Foundation

/// A model that cleans up and rewrites text.
public enum TextModel: String, CaseIterable, Codable, Sendable {
    case haiku = "claude-haiku-5-5"
    case luna = "gpt-6-luna"

    public var name: String {
        switch self {
        case .haiku: "Haiku"
        case .luna: "GPT Luna"
        }
    }

    public var provider: Provider { self == .luna ? .openAI : .anthropic }

    /// US dollars, from platform.claude.com/docs/en/about-claude/pricing and
    /// developers.openai.com/api/docs/pricing (December 2026).
    func cost(input: Int, output: Int) -> Double {
        let (inputPrice, outputPrice): (Double, Double) = switch self {
        case .haiku: input > 100_000 ? (0.5, 2.5) : (0.1, 0.5)
        case .luna: (0.1, 0.5)
        }
        return (Double(input) * inputPrice + Double(output) * outputPrice) / 1_000_000
    }
}

/// What one request for text used, as reported by the API.
public struct TokenUsage: Equatable, Sendable {
    public let model: TextModel
    public let input: Int
    public let output: Int

    public init(model: TextModel, input: Int, output: Int) {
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

    /// What one model used.
    public struct ModelTotals: Codable, Equatable, Sendable {
        /// `words` are those it transcribed or cleaned up, depending on what the model does.
        public var requests = 0, inputTokens = 0, outputTokens = 0, words = 0, seconds = 0.0, cost = 0.0

        static func + (a: ModelTotals, b: ModelTotals) -> ModelTotals {
            ModelTotals(requests: a.requests + b.requests, inputTokens: a.inputTokens + b.inputTokens,
                        outputTokens: a.outputTokens + b.outputTokens, words: a.words + b.words, seconds: a.seconds + b.seconds, cost: a.cost + b.cost)
        }
    }

    /// A line of the table on the Usage page.
    public struct ModelUse: Identifiable, Equatable, Sendable {
        public let id: String, name: String, totals: ModelTotals
        /// Whether it turns speech into text, rather than working on the text.
        public var isSpeech: Bool { id == UsageLog.speechModel || id == UsageLog.appleSpeech }
        public var isFree: Bool { id == UsageLog.appleSpeech }
    }

    /// Every model in a fixed order, so each keeps its colour in charts.
    public static let modelIDs = [TextModel.haiku.rawValue, retiredSonnet, TextModel.luna.rawValue, speechModel, appleSpeech]

    public static func modelName(_ id: String) -> String {
        switch id {
        case appleSpeech: "Apple"
        case retiredSonnet: "Sonnet"
        default: TextModel(rawValue: id)?.name ?? id
        }
    }

    /// No longer offered, but still in older logs.
    static let retiredSonnet = "claude-sonnet-5-6"

    static let appleSpeech = "apple"

    static let speechModel = OpenAITranscriber.model

    /// Keyed by local date, like "2026-12-27".
    private var days: [String: Totals] = [:]
    /// Keyed by local date, then by model ID.
    private var models: [String: [String: ModelTotals]] = [:]

    public init() {}

    /// Logs from before models were counted don't have them.
    public init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        days = try values.decode([String: Totals].self, forKey: .days)
        models = try values.decodeIfPresent([String: [String: ModelTotals]].self, forKey: .models) ?? [:]
    }

    public mutating func addDictation(words: Int, by engine: SpeechEngine = .apple, at date: Date = .now, calendar: Calendar = .current) {
        days[Self.key(date, calendar), default: Totals()].words += words
        days[Self.key(date, calendar), default: Totals()].dictations += 1
        // Apple's share is whatever is left, so it doesn't have to be stored.
        if engine == .openAI { add(ModelTotals(words: words), to: Self.speechModel, on: Self.key(date, calendar)) }
    }

    public mutating func add(_ usage: TokenUsage, at date: Date = .now, calendar: Calendar = .current) {
        var day = days[Self.key(date, calendar)] ?? Totals()
        day.inputTokens += usage.input
        day.outputTokens += usage.output
        day.cost += usage.cost
        days[Self.key(date, calendar)] = day
        add(ModelTotals(requests: 1, inputTokens: usage.input, outputTokens: usage.output, cost: usage.cost),
            to: usage.model.rawValue, on: Self.key(date, calendar))
    }

    /// Adds a recording that OpenAI transcribed.
    public mutating func addSpeech(seconds: Double, at date: Date = .now, calendar: Calendar = .current) {
        let cost = seconds / 60 * OpenAITranscriber.pricePerMinute
        days[Self.key(date, calendar), default: Totals()].cost += cost
        add(ModelTotals(requests: 1, seconds: seconds, cost: cost), to: Self.speechModel, on: Self.key(date, calendar))
    }

    /// What turned speech into text, the most words first.
    public func speech(_ period: Period?, containing date: Date = .now, calendar: Calendar = .current) -> [ModelUse] {
        let all = period.map { totals($0, containing: date, calendar: calendar) } ?? total
        let paid = models(period, containing: date, calendar: calendar).filter(\.isSpeech)
        let sum = Self.sum(paid)
        let apple = ModelTotals(requests: max(0, all.dictations - sum.requests), words: max(0, all.words - sum.words))
        let uses = paid + [ModelUse(id: Self.appleSpeech, name: Self.modelName(Self.appleSpeech), totals: apple)]
        return uses.filter { $0.totals.words > 0 || $0.totals.requests > 0 }.sorted { $0.totals.words > $1.totals.words }
    }

    public static func sum(_ uses: [ModelUse]) -> ModelTotals { uses.map(\.totals).reduce(ModelTotals(), +) }

    /// Adds the words of a dictation to the model that cleaned it up.
    public mutating func addWords(_ words: Int, cleanedBy model: TextModel, at date: Date = .now, calendar: Calendar = .current) {
        add(ModelTotals(words: words), to: model.rawValue, on: Self.key(date, calendar))
    }

    private mutating func add(_ totals: ModelTotals, to model: String, on day: String) {
        models[day, default: [:]][model] = (models[day]?[model] ?? ModelTotals()) + totals
    }

    /// What each model used, the most expensive first. Without a period, since the beginning.
    public func models(_ period: Period?, containing date: Date = .now, calendar: Calendar = .current) -> [ModelUse] {
        let keys = period.map { Self.keys($0, containing: date, calendar) } ?? Array(models.keys)
        var sums: [String: ModelTotals] = [:]
        for key in keys { sums.merge(models[key] ?? [:], uniquingKeysWith: +) }
        return sums.map { id, totals in ModelUse(id: id, name: Self.modelName(id), totals: totals) }
            .sorted { ($0.totals.cost, $1.name) > ($1.totals.cost, $0.name) }
    }

    public var total: Totals { days.values.reduce(Totals(), +) }

    /// Totals for the day, week or month that contains `date`.
    public func totals(_ period: Period, containing date: Date = .now, calendar: Calendar = .current) -> Totals {
        Self.keys(period, containing: date, calendar).compactMap { days[$0] }.reduce(Totals(), +)
    }

    private static func keys(_ period: Period, containing date: Date, _ calendar: Calendar) -> [String] {
        guard let interval = calendar.dateInterval(of: period.component, for: date) else { return [] }
        var keys: [String] = [], day = interval.start
        while day < interval.end {
            keys.append(key(day, calendar))
            guard let next = calendar.date(byAdding: .day, value: 1, to: day) else { break }
            day = next
        }
        return keys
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

extension UsageLog.ModelTotals {
    /// Counts added in later versions are missing from older logs.
    public init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        self.init(requests: try values.decodeIfPresent(Int.self, forKey: .requests) ?? 0,
                  inputTokens: try values.decodeIfPresent(Int.self, forKey: .inputTokens) ?? 0,
                  outputTokens: try values.decodeIfPresent(Int.self, forKey: .outputTokens) ?? 0,
                  words: try values.decodeIfPresent(Int.self, forKey: .words) ?? 0,
                  seconds: try values.decodeIfPresent(Double.self, forKey: .seconds) ?? 0,
                  cost: try values.decodeIfPresent(Double.self, forKey: .cost) ?? 0)
    }
}

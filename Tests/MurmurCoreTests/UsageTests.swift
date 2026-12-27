import Foundation
import Testing
@testable import MurmurCore

struct UsageTests {
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .iso8601)
        calendar.timeZone = TimeZone(identifier: "Europe/Berlin")!
        return calendar
    }()

    private func date(_ year: Int, _ month: Int, _ day: Int) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: 12))!
    }

    @Test func costsFollowThePriceList() {
        func cost(_ model: ClaudeModel, _ input: Int, _ output: Int) -> Double {
            TokenUsage(model: model, input: input, output: output).cost
        }
        #expect(abs(cost(.haiku, 100_000, 100_000) - 0.06) < 1e-9)
        #expect(abs(cost(.haiku, 200_000, 100_000) - 0.35) < 1e-9)
        #expect(abs(cost(.sonnet, 1_000_000, 1_000_000) - 12) < 1e-9)
    }

    @Test func periodsAddUp() throws {
        var log = UsageLog()
        // Sunday 27 December 2026; the ISO week starts on Monday the 21st.
        log.addDictation(words: 10, at: date(2026, 12, 27), calendar: calendar)
        log.addDictation(words: 20, at: date(2026, 12, 21), calendar: calendar)
        log.addDictation(words: 40, at: date(2026, 12, 20), calendar: calendar)
        log.addDictation(words: 80, at: date(2026, 11, 30), calendar: calendar)
        log.add(TokenUsage(model: .sonnet, input: 1000, output: 100), at: date(2026, 11, 30), calendar: calendar)
        let now = date(2026, 12, 27)
        #expect(log.totals(.day, containing: now, calendar: calendar).words == 10)
        #expect(log.totals(.week, containing: now, calendar: calendar).words == 30)
        #expect(log.totals(.month, containing: now, calendar: calendar).words == 70)
        #expect(log.totals(.month, containing: now, calendar: calendar).cost == 0)
        #expect(log.total.words == 150 && log.total.dictations == 4)
        #expect(abs(log.total.cost - 0.003) < 1e-9)
        #expect(log.history(.month, count: 3, until: now, calendar: calendar).map(\.totals.words) == [0, 80, 70])
        #expect(try JSONDecoder().decode(UsageLog.self, from: JSONEncoder().encode(log)) == log)
    }

    @Test func countsWordsInAnyLanguage() {
        #expect(UsageLog.words(in: "Let's meet on Wednesday, at ten.") == 6)
        #expect(UsageLog.words(in: "Können wir das verschieben?") == 4)
        #expect(UsageLog.words(in: "") == 0)
        #expect(UsageLog.words(in: "今日は天気がいい") > 1)
    }
}

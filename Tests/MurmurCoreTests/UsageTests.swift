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
        func cost(_ model: TextModel, _ input: Int, _ output: Int) -> Double {
            TokenUsage(model: model, input: input, output: output).cost
        }
        #expect(abs(cost(.haiku, 100_000, 100_000) - 0.06) < 1e-9)
        #expect(abs(cost(.haiku, 200_000, 100_000) - 0.35) < 1e-9)
        #expect(abs(cost(.sonnet, 1_000_000, 1_000_000) - 12) < 1e-9)
        #expect(abs(cost(.luna, 1_000_000, 1_000_000) - 0.6) < 1e-9)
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

    @Test func speechOnlyAddsToTheCost() {
        var log = UsageLog()
        log.addSpeech(seconds: 3600)
        #expect(abs(log.total.cost - 0.27) < 1e-9 && log.total.words == 0 && log.total.inputTokens == 0)
    }

    @Test func modelsAreCountedSeparately() throws {
        var log = UsageLog()
        let now = date(2026, 12, 29)
        log.add(TokenUsage(model: .haiku, input: 1000, output: 100), at: now, calendar: calendar)
        log.add(TokenUsage(model: .haiku, input: 500, output: 50), at: now, calendar: calendar)
        log.add(TokenUsage(model: .luna, input: 10, output: 1), at: date(2026, 11, 3), calendar: calendar)
        log.addSpeech(seconds: 120, at: now, calendar: calendar)

        let today = log.models(.day, containing: now, calendar: calendar)
        #expect(today.map(\.name) == ["gpt-transcribe", "Haiku"])
        #expect(today[0].isSpeech && today[0].totals.seconds == 120)
        #expect(today[1].totals.requests == 2 && today[1].totals.inputTokens == 1500 && today[1].totals.outputTokens == 150)
        #expect(log.models(nil, containing: now, calendar: calendar).map(\.name) == ["gpt-transcribe", "Haiku", "GPT Luna"])
        #expect(try JSONDecoder().decode(UsageLog.self, from: JSONEncoder().encode(log)) == log)
    }

    @Test func logsFromBeforeModelsWereCountedStillOpen() throws {
        let old = #"{"days":{"2026-12-28":{"outputTokens":7809,"dictations":77,"inputTokens":80113,"words":3457,"cost":0.0119158}}}"#
        var log = try JSONDecoder().decode(UsageLog.self, from: Data(old.utf8))
        log.add(TokenUsage(model: .haiku, input: 1000, output: 100), at: date(2026, 12, 28), calendar: calendar)
        let uses = log.models(.day, containing: date(2026, 12, 28), calendar: calendar)
        #expect(log.total.words == 3457)
        #expect(uses.map(\.isEarlier) == [false, true])
        #expect(uses[1].totals.inputTokens == 80113 && abs(uses[1].totals.cost - 0.0119158) < 1e-9)
    }

    @Test func countsWordsInAnyLanguage() {
        #expect(UsageLog.words(in: "Let's meet on Wednesday, at ten.") == 6)
        #expect(UsageLog.words(in: "Können wir das verschieben?") == 4)
        #expect(UsageLog.words(in: "") == 0)
        #expect(UsageLog.words(in: "今日は天気がいい") > 1)
    }
}

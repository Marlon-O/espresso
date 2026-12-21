import Foundation
import Testing
@testable import EspressoCore

@Suite struct DurationTests {
    @Test(arguments: [
        ("2h", 7200.0), ("90m", 5400), ("1h30m", 5400), ("45", 2700), ("30s", 30),
        ("1d", 86400), (" 2H ", 7200), ("1h 30m", 5400),
    ])
    func parses(_ text: String, _ seconds: Double) {
        #expect(DurationFormat.parse(text) == seconds)
    }

    @Test(arguments: ["", "h", "abc", "-5m", "0", "0m", "2x", "1h30", "m5", "1.5h"])
    func rejects(_ text: String) { #expect(DurationFormat.parse(text) == nil) }

    @Test func hugeValuesAreCappedAtOneYear() {
        #expect(DurationFormat.parse("999999999999999999999999m") == DurationFormat.maximum)
        #expect(DurationFormat.parse("99999d") == DurationFormat.maximum)
    }

    @Test func countdowns() {
        #expect(DurationFormat.compact(6130) == "1:42")
        #expect(DurationFormat.compact(125) == "2:05")
        #expect(DurationFormat.full(6130) == "1:42:10")
        #expect(DurationFormat.full(59) == "0:59")
        #expect(DurationFormat.full(-4) == "0:00")
    }

    @Test func labels() {
        #expect(DurationFormat.label(900) == "15 minutes")
        #expect(DurationFormat.label(3600) == "1 hour")
        #expect(DurationFormat.label(5400) == "1 hour 30 minutes")
        #expect(DurationFormat.label(30) == "30 seconds")
    }

    @Test func clockTimePicksNextOccurrence() {
        #expect(ClockTime.parse("18:00")?.next(after: at(21, 9), calendar: utc) == at(21, 18))
        #expect(ClockTime.parse("8:30")?.next(after: at(21, 9), calendar: utc) == at(22, 8, 30))
        #expect(ClockTime.parse("9:00")?.next(after: at(21, 9), calendar: utc) == at(22, 9))
        #expect(ClockTime.parse("6pm") == ClockTime(hour: 18, minute: 0))
        #expect(ClockTime.parse("12am") == ClockTime(hour: 0, minute: 0))
        #expect(ClockTime.parse("12:15pm") == ClockTime(hour: 12, minute: 15))
    }

    @Test(arguments: ["", "25:00", "12:60", "13pm", "0am", "noon", "18"])
    func rejectsBadClockTimes(_ text: String) { #expect(ClockTime.parse(text) == nil) }
}

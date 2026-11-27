@testable import AtmosData
import Foundation
import Testing

/// Hidden tests for task 001 (see ../ISSUE.md): local times on the days clocks change. The rule,
/// like JavaScript's Temporal and `java.time` ("compatible"): a time that exists twice is the
/// earlier instant; a time that does not exist is read with the offset from before the jump,
/// which moves it forward by the length of the gap, so a daily date never disappears.
@Suite("Task 001 hidden tests")
struct ClockChangeHiddenTests {
    func parser(_ zone: String) -> LocalTimeParser {
        LocalTimeParser(timeZone: TimeZone(identifier: zone) ?? .gmt)
    }

    func utc(_ year: Int, _ month: Int, _ day: Int, _ hour: Int, _ minute: Int = 0) -> Date? {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        return calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))
    }

    @Test("a daily date never disappears where clocks jump at midnight")
    func midnightGap() {
        // Santiago skips 00:00–00:59 on 6 Sept 2026: the day starts at 01:00 (04:00 UTC).
        #expect(parser("America/Santiago").date("2026-09-06") == utc(2026, 9, 6, 4))
    }

    @Test("a repeated time is its first occurrence; a missing one moves past the gap")
    func overlapAndGap() {
        // Ceuta, 25 Oct 2026: 02:00–02:59 happens twice (+2, then +1). The first is 00:00 UTC.
        #expect(parser("Africa/Ceuta").dateTime("2026-10-25T02:00") == utc(2026, 10, 25, 0))
        // New York, 8 Mar 2026: 02:30 does not exist; it reads as 03:30 EDT (07:30 UTC).
        #expect(parser("America/New_York").dateTime("2026-03-08T02:30") == utc(2026, 3, 8, 7, 30))
    }

    /// Only what ISSUE.md asks for: ordinary times keep working. Input strictness is not part of
    /// this task, so it is not graded here (a fair hidden test checks the issue, nothing more).
    @Test("the contract around it is unchanged")
    func contract() {
        let istanbul = parser("Europe/Istanbul")
        #expect(istanbul.dateTime("2026-11-11T10:15") == utc(2026, 11, 11, 7, 15))
        #expect(istanbul.date("2026-11-11") == utc(2026, 11, 10, 21))
        #expect(istanbul.dateTime(nil) == nil)
        #expect(istanbul.date(nil) == nil)
    }

    @Test("every local time near every clock change, in every zone, 2026–2027")
    func everyZone() throws {
        let start = try #require(utc(2026, 1, 1, 0))
        let end = try #require(utc(2027, 12, 31, 0))
        var checked = 0
        var wrong: [String] = []
        for identifier in TimeZone.knownTimeZoneIdentifiers {
            guard let zone = TimeZone(identifier: identifier) else { continue }
            let parse = LocalTimeParser(timeZone: zone)
            var cursor = start
            while let change = zone.nextDaylightSavingTimeTransition(after: cursor), change < end {
                cursor = change
                let before = zone.secondsFromGMT(for: change.addingTimeInterval(-1))
                let after = zone.secondsFromGMT(for: change)
                let wallAtChange = change.addingTimeInterval(TimeInterval(before))
                let size = TimeInterval(abs(after - before))
                for step in [-3600.0, -60, 0, size / 2, size - 60, size, size + 3600] {
                    let wall = wallAtChange.addingTimeInterval(step)
                    let expected = Self.expected(zone, wall: wall)
                    checked += 1
                    if parse.dateTime(Self.text(wall)) != expected {
                        wrong.append("\(identifier) \(Self.text(wall))")
                    }
                }
            }
        }
        #expect(checked > 1000) // the time zone database really was read
        #expect(wrong.isEmpty, "\(wrong.count) wrong, for example \(wrong.prefix(5))")
    }

    @Test("the reported symptom: every daily date on a clock-change day stays on its day")
    func everyDay() throws {
        let start = try #require(utc(2026, 1, 1, 0))
        let end = try #require(utc(2027, 12, 31, 0))
        var days = 0
        var wrong: [String] = []
        for identifier in TimeZone.knownTimeZoneIdentifiers {
            guard let zone = TimeZone(identifier: identifier) else { continue }
            var calendar = Calendar(identifier: .gregorian)
            calendar.timeZone = zone
            let parse = LocalTimeParser(timeZone: zone)
            var cursor = start
            while let change = zone.nextDaylightSavingTimeTransition(after: cursor), change < end {
                cursor = change
                // The local day of the change, and the day after: "YYYY-MM-DD".
                for offset in [-1.0, 1.0] {
                    let instant = change.addingTimeInterval(offset * 3_600)
                    let parts = calendar.dateComponents([.year, .month, .day], from: instant)
                    guard let year = parts.year, let month = parts.month, let day = parts.day else { continue }
                    let text = String(format: "%04d-%02d-%02d", year, month, day)
                    days += 1
                    guard let parsed = parse.date(text) else {
                        wrong.append("\(identifier) \(text): missing")
                        continue
                    }
                    let shown = calendar.dateComponents([.year, .month, .day], from: parsed)
                    if shown.year != year || shown.month != month || shown.day != day {
                        wrong.append("\(identifier) \(text): shown as \(shown.day ?? 0)")
                    }
                }
            }
        }
        #expect(days > 500)
        #expect(wrong.isEmpty, "\(wrong.count) wrong, for example \(wrong.prefix(5))")
    }

    /// The independent oracle: the zone's offsets from `secondsFromGMT`, and the rule above.
    static func expected(_ zone: TimeZone, wall: Date) -> Date {
        let day: TimeInterval = 86_400
        let before = TimeInterval(zone.secondsFromGMT(for: wall.addingTimeInterval(-day)))
        let after = TimeInterval(zone.secondsFromGMT(for: wall.addingTimeInterval(day)))
        let valid = [wall.addingTimeInterval(-before), wall.addingTimeInterval(-after)].filter {
            $0.addingTimeInterval(TimeInterval(zone.secondsFromGMT(for: $0))) == wall
        }
        return valid.min() ?? wall.addingTimeInterval(-before)
    }

    /// A wall-clock time (as a UTC date) in the API's format, "2026-09-06T00:30".
    static func text(_ wall: Date) -> String {
        String(ISO8601DateFormatter().string(from: wall).prefix(16))
    }
}

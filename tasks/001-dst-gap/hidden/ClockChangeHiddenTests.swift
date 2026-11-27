@testable import AtmosData
import Foundation
import Testing

/// Local times on the days clocks change (the "missing day" bug, found after 1.0). The rule,
/// like JavaScript's Temporal and `java.time` ("compatible"): a time that exists twice is the
/// earlier instant; a time that does not exist is read with the offset from before the jump,
/// which moves it forward by the length of the gap, so a daily date never disappears.
@Suite("LocalTimeParser on clock-change days")
struct ClockChangeTests {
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

    @Test("any other text is refused, not guessed")
    func otherFormats() {
        let istanbul = parser("Europe/Istanbul")
        for text in ["", "2026-11-11 10:15", "2026-11-11T10:15:00Z", "11/11/2026", "2026-11-1T10:15",
                     "2026-13-01T10:00", "2026-04-31T10:00", "2026-11-11T24:00", "２０２６-11-11T10:15"] {
            #expect(istanbul.dateTime(text) == nil, "\(text)")
        }
        #expect(istanbul.date("2026-11-11T10:15") == nil)
        #expect(istanbul.dateTime(nil) == nil)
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

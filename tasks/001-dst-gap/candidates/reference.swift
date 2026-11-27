import Foundation

/// Reads Open-Meteo's local date/time strings ("2026-09-06T00:30", "2026-09-06") in one time
/// zone.
///
/// On the days clocks change, a local time can exist twice (clocks go back) or not at all (clocks
/// jump forward). The rule, like JavaScript's Temporal and `java.time` ("compatible"): a repeated
/// time is the earlier instant; a missing time is read with the offset from before the jump,
/// which moves it forward by the length of the gap. `DateFormatter` returned nil for a missing
/// midnight, so that day disappeared from the 7-day list (Santiago, 6 Sept 2026).
struct LocalTimeParser {
    private let timeZone: TimeZone

    init(timeZone: TimeZone) {
        self.timeZone = timeZone
    }

    func dateTime(_ text: String?) -> Date? {
        text.flatMap { Self.wallClock($0, withTime: true) }.map(instant)
    }

    func date(_ text: String?) -> Date? {
        text.flatMap { Self.wallClock($0, withTime: false) }.map(instant)
    }

    /// The instant a wall-clock time stands for in this zone (the rule above).
    private func instant(_ wall: Date) -> Date {
        let day: TimeInterval = 86_400
        let before = TimeInterval(timeZone.secondsFromGMT(for: wall.addingTimeInterval(-day)))
        let after = TimeInterval(timeZone.secondsFromGMT(for: wall.addingTimeInterval(day)))
        let valid = [wall.addingTimeInterval(-before), wall.addingTimeInterval(-after)].filter {
            $0.addingTimeInterval(TimeInterval(timeZone.secondsFromGMT(for: $0))) == wall
        }
        return valid.min() ?? wall.addingTimeInterval(-before)
    }

    private static let utc: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        return calendar
    }()

    /// "2026-09-06T00:30" (or "2026-09-06") as a wall-clock time stored as if it were UTC, or nil
    /// for any other text. Digits are read directly: no locale, no calendar of the phone.
    private static func wallClock(_ text: String, withTime: Bool) -> Date? {
        let pattern = withTime ? "dddd-dd-ddTdd:dd" : "dddd-dd-dd"
        guard text.count == pattern.count,
              zip(text, pattern).allSatisfy({ $1 == "d" ? $0.isASCII && $0.isNumber : $0 == $1 })
        else { return nil }
        let numbers = text.split(whereSeparator: { "-T:".contains($0) }).compactMap { Int($0) }
        let ranges = [1...9_999, 1...12, 1...31, 0...23, 0...59]
        guard numbers.count == (withTime ? 5 : 3),
              zip(numbers, ranges).allSatisfy({ $1.contains($0) })
        else { return nil }
        let parts = DateComponents(
            year: numbers[0], month: numbers[1], day: numbers[2],
            hour: withTime ? numbers[3] : 0, minute: withTime ? numbers[4] : 0
        )
        // A date that does not exist (31 April) is refused, not moved to 1 May.
        guard let wall = utc.date(from: parts), utc.component(.day, from: wall) == numbers[2] else { return nil }
        return wall
    }
}

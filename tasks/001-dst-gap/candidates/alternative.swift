import Foundation

/// Reads Open-Meteo's local date/time strings ("2026-09-06T00:30", "2026-09-06") in one time
/// zone, with the "compatible" rule on clock-change days (see the task's ISSUE.md).
///
/// A different method from the reference fix: let `Calendar` read the components in the zone,
/// then check the result by turning it back into a clock reading. Try the zone's offsets
/// around that day, the larger first, and keep the first instant whose clock shows the text;
/// the larger offset is the earlier instant, so a repeated time is its first occurrence. If no
/// offset works, the time fell into a gap: use the offset from before the jump.
struct LocalTimeParser {
    private let calendar: Calendar

    init(timeZone: TimeZone) {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        self.calendar = calendar
    }

    func dateTime(_ text: String?) -> Date? {
        text.flatMap { parse($0, withTime: true) }
    }

    func date(_ text: String?) -> Date? {
        text.flatMap { parse($0, withTime: false) }
    }

    private func parse(_ text: String, withTime: Bool) -> Date? {
        let pattern = withTime ? "dddd-dd-ddTdd:dd" : "dddd-dd-dd"
        guard text.count == pattern.count,
              zip(text, pattern).allSatisfy({ $1 == "d" ? $0.isASCII && $0.isNumber : $0 == $1 })
        else { return nil }
        let numbers = text.split(whereSeparator: { "-T:".contains($0) }).compactMap { Int($0) }
        guard numbers.count == (withTime ? 5 : 3) else { return nil }
        let wanted = DateComponents(
            year: numbers[0], month: numbers[1], day: numbers[2],
            hour: withTime ? numbers[3] : 0, minute: withTime ? numbers[4] : 0
        )
        guard (1...12).contains(numbers[1]), (1...31).contains(numbers[2]),
              (0...23).contains(wanted.hour ?? -1), (0...59).contains(wanted.minute ?? -1)
        else { return nil }
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = .gmt
        guard let wall = utc.date(from: wanted), utc.component(.day, from: wall) == numbers[2] else { return nil }
        let zone = calendar.timeZone
        let day: TimeInterval = 86_400
        let offsetBefore = zone.secondsFromGMT(for: wall.addingTimeInterval(-day))
        let offsetAfter = zone.secondsFromGMT(for: wall.addingTimeInterval(day))
        let offsets = Set([offsetBefore, zone.secondsFromGMT(for: wall), offsetAfter])
        for offset in offsets.sorted(by: >) {
            let instant = wall.addingTimeInterval(-TimeInterval(offset))
            let shown = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: instant)
            if shown.year == wanted.year, shown.month == wanted.month, shown.day == wanted.day,
               shown.hour == wanted.hour, shown.minute == wanted.minute {
                return instant
            }
        }
        return wall.addingTimeInterval(-TimeInterval(offsetBefore))
    }
}

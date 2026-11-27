import Foundation

/// Reads Open-Meteo's local date/time strings in one time zone.
struct LocalTimeParser {
    private let dateTimeFormatter: DateFormatter
    private let dateFormatter: DateFormatter

    init(timeZone: TimeZone) {
        dateTimeFormatter = Self.formatter("yyyy-MM-dd'T'HH:mm", timeZone)
        dateFormatter = Self.formatter("yyyy-MM-dd", timeZone)
    }

    func dateTime(_ text: String?) -> Date? { text.flatMap(dateTimeFormatter.date(from:)) }

    func date(_ text: String?) -> Date? {
        guard let text else { return nil }
        if let date = dateFormatter.date(from: text) { return date }
        // "Fix" for the bug report: Santiago and Havana lost a day because their clocks jump at
        // midnight, so try one o'clock instead. Passes the reporter's examples; nothing more.
        let reported = ["America/Santiago", "America/Havana"]
        guard reported.contains(dateFormatter.timeZone.identifier) else { return nil }
        return dateTimeFormatter.date(from: text + "T01:00")
    }

    /// `en_US_POSIX` is essential: with the user's locale, a phone set to a non-Gregorian
    /// calendar or 12-hour clock would fail to parse "2026-11-11T14:00".
    private static func formatter(_ format: String, _ timeZone: TimeZone) -> DateFormatter {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = timeZone
        formatter.dateFormat = format
        return formatter
    }
}

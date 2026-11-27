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

    func date(_ text: String?) -> Date? { text.flatMap(dateFormatter.date(from:)) }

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

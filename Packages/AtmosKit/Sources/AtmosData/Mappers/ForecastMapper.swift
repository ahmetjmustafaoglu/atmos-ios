import AtmosDomain
import Foundation

/// Turns the JSON-shaped ``ForecastDTO`` into the domain ``Forecast``.
///
/// - `requested` are the coordinates **we asked for**: the API snaps them to its grid
///   (API_CONTRACT §1, point 5), so the response's own coordinates are ignored.
/// - Times like `2026-11-11T10:15` are local to the place and have no offset; they are read
///   in the place's time zone and become real instants (`Date`).
/// - Current conditions are required. Hourly and daily entries are zipped from parallel
///   arrays; an incomplete entry is **skipped**, not fatal.
enum ForecastMapper {
    static func map(_ dto: ForecastDTO, requested: Coordinates, fetchedAt: Date) throws -> Forecast {
        let timeZone = timeZone(named: dto.timezone, offsetSeconds: dto.utcOffsetSeconds)
        let parser = LocalTimeParser(timeZone: timeZone)
        guard let current = dto.current.flatMap({ mapCurrent($0, parser) }) else {
            throw InvalidResponseError(reason: "Missing current conditions")
        }
        return Forecast(
            coordinates: requested,
            timeZone: timeZone,
            current: current,
            hourly: dto.hourly.map { mapHourly($0, parser) } ?? [],
            daily: dto.daily.map { mapDaily($0, parser) } ?? [],
            fetchedAt: fetchedAt
        )
    }

    private static func mapCurrent(_ dto: CurrentDTO, _ parser: LocalTimeParser) -> CurrentWeather? {
        guard let time = parser.dateTime(dto.time),
              let temperature = dto.temperature,
              let humidity = dto.relativeHumidity,
              let wind = dto.windSpeed else { return nil }
        return CurrentWeather(
            time: time,
            temperature: Temperature(celsius: temperature),
            feelsLike: Temperature(celsius: dto.apparentTemperature ?? temperature),
            humidityPercent: humidity,
            windSpeed: WindSpeed(kilometersPerHour: wind),
            condition: WeatherCondition(wmoCode: dto.weatherCode),
            // The API sends 1 or 0. Unknown? Assume day: a sun icon is the safer default.
            isDay: dto.isDay != 0
        )
    }

    private static func mapHourly(_ dto: HourlyDTO, _ parser: LocalTimeParser) -> [HourlyForecast] {
        let times = dto.time ?? []
        return times.indices.compactMap { index in
            guard let time = parser.dateTime(times[index]),
                  let temperature = dto.temperature?[safe: index] ?? nil else { return nil }
            return HourlyForecast(
                time: time,
                temperature: Temperature(celsius: temperature),
                condition: WeatherCondition(wmoCode: dto.weatherCode?[safe: index] ?? nil),
                precipitationChancePercent: dto.precipitationProbability?[safe: index] ?? nil
            )
        }
    }

    private static func mapDaily(_ dto: DailyDTO, _ parser: LocalTimeParser) -> [DailyForecast] {
        let days = dto.time ?? []
        return days.indices.compactMap { index in
            guard let date = parser.date(days[index]),
                  let minimum = dto.temperatureMin?[safe: index] ?? nil,
                  let maximum = dto.temperatureMax?[safe: index] ?? nil else { return nil }
            return DailyForecast(
                date: date,
                condition: WeatherCondition(wmoCode: dto.weatherCode?[safe: index] ?? nil),
                minTemperature: Temperature(celsius: minimum),
                maxTemperature: Temperature(celsius: maximum),
                sunrise: parser.dateTime(dto.sunrise?[safe: index] ?? nil),
                sunset: parser.dateTime(dto.sunset?[safe: index] ?? nil)
            )
        }
    }

    /// The named zone handles daylight saving; fall back to the fixed offset, then UTC.
    static func timeZone(named name: String?, offsetSeconds: Int?) -> TimeZone {
        name.flatMap(TimeZone.init(identifier:))
            ?? offsetSeconds.flatMap(TimeZone.init(secondsFromGMT:))
            ?? .gmt
    }
}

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

extension Array {
    /// The element at `index`, or `nil` when the array is shorter: parallel arrays from the
    /// API may have different lengths, and that must not crash.
    subscript(safe index: Int) -> Element? {
        indices.contains(index) ? self[index] : nil
    }
}

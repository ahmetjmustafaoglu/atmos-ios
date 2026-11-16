import XCTest

/// End to end on the iOS Simulator, against the **real** Open-Meteo API: no fakes.
///
/// The journey of a user without location permission (F-02, US-04, US-05): Home explains →
/// search → add → choose → the forecast is shown. Elements are found by accessibility
/// identifier, not by text, so the same test runs in every language.
///
/// When `ATMOS_SCREENSHOTS_DIR` is set (CI: `TEST_RUNNER_ATMOS_SCREENSHOTS_DIR`), each step is
/// saved as a PNG there; that is how the README screenshots are made.
final class CitySearchJourneyTests: XCTestCase {
    private let istanbulID = 745_044
    /// The real API: the app itself may take ~48 s (a 15 s timeout and two retries with
    /// back-off), so the test waits longer than that. 30 s failed once on `main` while the app
    /// was still correctly retrying (the same lesson as the React Native and Flutter apps).
    private let network: TimeInterval = 60

    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor
    func testJourneyInEnglish() {
        runJourney(language: "en")
    }

    @MainActor
    func testJourneyInArabic() {
        runJourney(language: "ar")
    }

    @MainActor
    func testJourneyInTurkish() {
        runJourney(language: "tr")
    }

    @MainActor
    private func runJourney(language: String) {
        let app = XCUIApplication()
        app.launchArguments += ["-AppleLanguages", "(\(language))", "-AppleLocale", language, "-uiTestingReset"]
        app.launch()

        // Home: no permission yet, so the explanation is shown instead of an error.
        let searchCity = app.buttons["message.secondaryAction"]
        XCTAssertTrue(searchCity.waitForExistence(timeout: network))
        save(app, "home_needs_location", language)
        searchCity.tap()

        // Cities: a real, debounced search.
        let field = app.searchFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        field.tap()
        field.typeText("Istanbul")
        let add = app.buttons["cities.add.\(istanbulID)"]
        XCTAssertTrue(add.waitForExistence(timeout: network))
        save(app, "cities_search", language)
        add.tap()

        // The saved list: choose the city, which goes back to Home.
        let row = app.buttons["cities.place.city-\(istanbulID)"]
        XCTAssertTrue(row.waitForExistence(timeout: 10))
        row.tap()

        // Home: the real forecast for Istanbul.
        waitForForecast(app)
        save(app, "home", language)
    }

    /// Waits for the forecast like a user would: if the app shows its error screen (Open-Meteo
    /// answers shared CI machines with "429 Too Many Requests" now and then, and the app
    /// rightly does not retry a 4xx), tap "Try again", at most twice. A real bug still fails all
    /// three tries, and the failure lists the texts that were on the screen.
    @MainActor
    private func waitForForecast(_ app: XCUIApplication) {
        let hourly = app.staticTexts["home.hourly"]
        let tryAgain = app.buttons["message.action"]
        for _ in 0..<3 {
            if hourly.waitForExistence(timeout: network) { return }
            guard tryAgain.exists else { break }
            tryAgain.tap()
        }
        let texts = app.staticTexts.allElementsBoundByIndex.prefix(12).map(\.label)
        XCTFail("No forecast. On screen: \(texts.joined(separator: " | "))")
    }

    @MainActor
    private func save(_ app: XCUIApplication, _ name: String, _ language: String) {
        let screenshot = app.screenshot()
        let attachment = XCTAttachment(screenshot: screenshot)
        attachment.name = "\(name)_\(language)"
        attachment.lifetime = .keepAlways
        add(attachment)

        guard let directory = ProcessInfo.processInfo.environment["ATMOS_SCREENSHOTS_DIR"], !directory.isEmpty else {
            return
        }
        let url = URL(fileURLWithPath: directory).appendingPathComponent("ios_\(name)_\(language).png")
        try? FileManager.default.createDirectory(atPath: directory, withIntermediateDirectories: true)
        try? screenshot.pngRepresentation.write(to: url)
    }
}

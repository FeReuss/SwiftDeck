import CoreGraphics
import XCTest
@testable import NXLibraryCore

final class StatusItemsTests: XCTestCase {
    private let date = Date(timeIntervalSince1970: 1_795_000_000) // 18 Nov 2026, 11:06 UTC
    private let utc = TimeZone(identifier: "UTC")!

    /// ICU puts a narrow no-break space before AM/PM.
    private func plain(_ text: String) -> String { text.replacingOccurrences(of: "\u{202F}", with: " ") }

    func testTheClockFollowsTheRegionOrTheChosenHours() {
        let us = Locale(identifier: "en_US"), spain = Locale(identifier: "es_ES")
        XCTAssertEqual(plain(ClockText.time(date, format: .automatic, locale: us, timeZone: utc)), "11:06 AM")
        XCTAssertEqual(ClockText.time(date, format: .twentyFourHour, locale: us, timeZone: utc), "11:06")
        XCTAssertEqual(ClockText.time(date, format: .automatic, locale: spain, timeZone: utc), "11:06")
        XCTAssertNotEqual(ClockText.time(date, format: .twelveHour, locale: spain, timeZone: utc), "11:06",
                          "12-hour adds the half of the day")
        let evening = date.addingTimeInterval(8 * 3600)
        XCTAssertEqual(ClockText.time(evening, format: .twentyFourHour, locale: us, timeZone: utc), "19:06")
        XCTAssertEqual(plain(ClockText.time(evening, format: .twelveHour, locale: us, timeZone: utc)), "7:06 PM")
    }

    func testTheDateIsShortAndInTheRegionsLanguage() {
        XCTAssertEqual(ClockText.date(date, locale: Locale(identifier: "en_US"), timeZone: utc), "Wed, Nov 18")
        XCTAssertEqual(ClockText.date(date, locale: Locale(identifier: "es_ES"), timeZone: utc), "mié, 18 nov")
    }

    func testClockSettingsDecodeTolerantlyAndReset() throws {
        var settings = AppSettings()
        XCTAssertEqual(settings.clockFormat, .automatic)
        XCTAssertEqual(settings.clockContent, .time)
        settings.clockFormat = .twentyFourHour
        settings.clockContent = .timeAndDate
        let data = try JSONEncoder().encode(settings)
        let decoded = try JSONDecoder().decode(AppSettings.self, from: data)
        XCTAssertEqual(decoded.clockFormat, .twentyFourHour)
        XCTAssertEqual(decoded.clockContent, .timeAndDate)
        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        object["clockFormat"] = "sundial"
        object["clockContent"] = nil
        let odd = try JSONDecoder().decode(AppSettings.self, from: JSONSerialization.data(withJSONObject: object))
        XCTAssertEqual(odd.clockFormat, .automatic)
        XCTAssertEqual(odd.clockContent, .time)
        let reset = SettingsReset.resetShared(.look, in: settings)
        XCTAssertEqual(reset.clockFormat, .automatic)
        XCTAssertEqual(reset.clockContent, .time)
    }

    func testTheBatteryTone() {
        XCTAssertEqual(BatteryStatus(level: 55, pluggedIn: true).tone, .charging)
        XCTAssertEqual(BatteryStatus(level: 5, pluggedIn: true).tone, .charging, "plugged in wins over low")
        XCTAssertEqual(BatteryStatus(level: 20, pluggedIn: false).tone, .normal)
        XCTAssertEqual(BatteryStatus(level: 19, pluggedIn: false).tone, .low)
        XCTAssertEqual(BatteryStatus(level: 140, pluggedIn: false).level, 100)
    }

    func testTheBatteryFromPowerSources() {
        XCTAssertEqual(BatteryStatus(current: 32, maximum: 100, pluggedIn: false), BatteryStatus(level: 32, pluggedIn: false))
        XCTAssertEqual(BatteryStatus(current: 2_500, maximum: 5_000, pluggedIn: true)?.level, 50)
        XCTAssertNil(BatteryStatus(current: nil, maximum: 100, pluggedIn: false), "no battery, no icon")
        XCTAssertNil(BatteryStatus(current: 10, maximum: 0, pluggedIn: false))
    }

    func testAnAppIsOpenOnlyWithAWindowAndNotWhileClosing() {
        let processes = [
            OpenApps.Process(bundleID: "com.google.Chrome", pid: 10, isRegular: true, isTerminated: false),
            OpenApps.Process(bundleID: "com.apple.Safari", pid: 11, isRegular: true, isTerminated: false),
            OpenApps.Process(bundleID: "com.apple.Music", pid: 12, isRegular: true, isTerminated: false),
            OpenApps.Process(bundleID: "com.example.agent", pid: 13, isRegular: false, isTerminated: false),
            OpenApps.Process(bundleID: "com.example.gone", pid: 14, isRegular: true, isTerminated: true),
        ]
        let big = CGSize(width: 900, height: 600)
        let windows = [
            OpenApps.Window(pid: 10, layer: 0, size: big, alpha: 1),
            OpenApps.Window(pid: 11, layer: 0, size: big, alpha: 1),
            // Music keeps only a status item and a sliver, no window to go back to.
            OpenApps.Window(pid: 12, layer: 25, size: CGSize(width: 30, height: 24), alpha: 1),
            OpenApps.Window(pid: 12, layer: 0, size: CGSize(width: 1, height: 1), alpha: 1),
            OpenApps.Window(pid: 13, layer: 0, size: big, alpha: 1),
            OpenApps.Window(pid: 14, layer: 0, size: big, alpha: 1),
        ]
        XCTAssertEqual(OpenApps.open(processes, windows: windows, closing: []), ["com.google.Chrome", "com.apple.Safari"])
        XCTAssertEqual(OpenApps.open(processes, windows: windows, closing: ["com.google.Chrome"]), ["com.apple.Safari"],
                       "an app SwiftDeck is closing shows as closed at once")
        XCTAssertEqual(OpenApps.running(processes), ["com.google.Chrome", "com.apple.Safari", "com.apple.Music"])
        XCTAssertFalse(OpenApps.Window(pid: 11, layer: 0, size: big, alpha: 0).counts, "an invisible window")
    }
}

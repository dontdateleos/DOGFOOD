import XCTest

/* Real taps on the simulator (scheme TapCheck, CI job taps): the tab bar, a page's button, and
   a row, each checked by what it opens. Made-up sample data only (-PMSample). */
final class TapCheckTests: XCTestCase {
    private func launch(_ extra: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-PMSample", "YES", "-PMNow", "2026-06-17T07:30:00+10:00", "-PMTimeZone", "Australia/Brisbane", "-PMTheme", "black"] + extra
            // TAPCHECK_OLD=1 (xcodebuild TEST_RUNNER_TAPCHECK_OLD=1): the buttons as they were before the fix.
            + (ProcessInfo.processInfo.environment["TAPCHECK_OLD"] == "1" ? ["-PMOldPress", "YES"] : [])
        app.launch()
        return app
    }

    private func shot(_ app: XCUIApplication, _ name: String) {
        let a = XCTAttachment(screenshot: app.screenshot()); a.name = name; a.lifetime = .keepAlways; add(a)
    }

    /// After the launch curtain (no -PMScreen, so it plays and goes as on the phone).
    func testTapsAfterLaunch() throws {
        let app = launch()
        sleep(5)
        shot(app, "start")
        app.buttons["Recover"].firstMatch.tap()
        sleep(1)
        shot(app, "after-tap-recover")
        XCTAssertTrue(app.staticTexts["03 \u{2014} RECOVER"].waitForExistence(timeout: 3), "tab bar tap did not open Recover")
        app.buttons["Plan"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["04 \u{2014} PLAN"].waitForExistence(timeout: 3), "tab bar tap did not open Plan")
        // A page's own button: Plan's Edit goals opens the goals editor over the tab.
        app.buttons["Edit goals"].firstMatch.tap()
        sleep(1)
        shot(app, "after-tap-goals")
        XCTAssertFalse(app.buttons["Edit goals"].isHittable && app.staticTexts["04 \u{2014} PLAN"].isHittable, "page button did nothing")
    }

    /// The same with the curtain skipped by a touch.
    func testTapsAfterSkippingTheCurtain() throws {
        let app = launch()
        sleep(1)
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        sleep(2)
        app.buttons["Fuel"].firstMatch.tap()
        sleep(1)
        shot(app, "skip-after-tap-fuel")
        XCTAssertTrue(app.staticTexts["02 \u{2014} FUEL"].waitForExistence(timeout: 3), "tab bar tap did not open Fuel after a skip")
    }
}

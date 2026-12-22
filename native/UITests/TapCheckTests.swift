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

    /// Train's cards: a swipe brings the next kind without leaving Train, and a tap starts it.
    func testTodayCards() throws {
        let app = launch(["-PMScreen", "train"])
        let lift = app.buttons["today-card-strength"].firstMatch
        XCTAssertTrue(lift.waitForExistence(timeout: 8), "no Strength card on Train")
        lift.swipeLeft()
        sleep(1)
        shot(app, "cards-swiped")
        XCTAssertTrue(app.staticTexts["01 \u{2014} TRAIN"].isHittable, "a swipe on the cards left Train")
        XCTAssertTrue(app.buttons["today-card-run"].firstMatch.isHittable, "the swipe did not bring Cardio")
        app.buttons["today-card-run"].firstMatch.swipeRight()
        sleep(1)
        lift.tap()
        sleep(2)
        shot(app, "cards-tapped")
        // The session's cards are up (the card under them still counts as there to a test).
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Log set '")).firstMatch.exists, "a tap on Strength did not open the session")
    }

    /// The lifts as cards: Log set, a swipe over the sets to the next lift, and a set held to delete it.
    func testLiftCards() throws {
        let app = launch(["-PMScreen", "loglong"])
        let log = app.buttons["Log set 1 of Lat Pulldown"].firstMatch
        XCTAssertTrue(log.waitForExistence(timeout: 8), "no lift card")
        log.tap()
        sleep(2)
        shot(app, "lift-logged")
        XCTAssertTrue(app.buttons["Log set 2 of Lat Pulldown"].firstMatch.exists, "Log set did not log the set")
        XCTAssertTrue(app.buttons["Add 30 seconds"].firstMatch.exists, "no rest clock after a logged set")
        app.swipeLeft()
        sleep(1)
        shot(app, "lift-swiped")
        XCTAssertTrue(app.buttons["Log set 1 of Barbell Row"].firstMatch.waitForExistence(timeout: 3), "the swipe did not bring the next lift")
        // Held on its reps, the set goes, and letting go does not open the wheel.
        let reps = app.buttons.matching(identifier: "set-reps-1-2").firstMatch
        XCTAssertTrue(reps.isHittable, "no third set on the second lift")
        reps.press(forDuration: 1.3)
        sleep(1)
        shot(app, "lift-held")
        XCTAssertTrue(app.buttons["Undo"].firstMatch.exists, "holding a set did not delete it")
        XCTAssertFalse(app.buttons.matching(identifier: "set-reps-1-2").firstMatch.exists, "the held set is still there")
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

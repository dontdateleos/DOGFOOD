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
        XCTAssertTrue(app.buttons["settings-recover"].waitForExistence(timeout: 3), "tab bar tap did not open Recover")
        app.buttons["Plan"].firstMatch.tap()
        XCTAssertTrue(app.buttons["settings-plan"].waitForExistence(timeout: 3), "tab bar tap did not open Plan")
        // A page's own button: Plan's Edit goals opens the goals editor over the tab.
        app.buttons["Edit goals"].firstMatch.tap()
        sleep(1)
        shot(app, "after-tap-goals")
        XCTAssertFalse(app.buttons["Edit goals"].isHittable && app.buttons["settings-plan"].isHittable, "page button did nothing")
    }

    /// Train's plan: a swipe or a word brings the next kind without leaving Train, and Resume opens the lift.
    func testTodayPlan() throws {
        let app = launch(["-PMScreen", "train"])
        let lift = app.buttons["today-strength"].firstMatch, cardio = app.buttons["today-run"].firstMatch
        XCTAssertTrue(lift.waitForExistence(timeout: 8), "no Strength on Train")
        let row = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Back Squat'")).firstMatch
        XCTAssertTrue(row.exists, "no lifts under Strength")
        row.swipeLeft()
        sleep(1)
        shot(app, "plan-swiped")
        XCTAssertTrue(app.buttons["settings-train"].isHittable, "a swipe on the plan left Train")
        XCTAssertTrue(cardio.isSelected, "the swipe did not bring Cardio")
        XCTAssertTrue(app.buttons["Rower"].firstMatch.isHittable, "Cardio's machines do not show")
        lift.tap()
        sleep(1)
        XCTAssertTrue(lift.isSelected, "a tap on Strength did not bring it back")
        app.buttons["Resume"].firstMatch.tap()
        sleep(2)
        shot(app, "plan-resumed")
        // The session's cards are up.
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Log set '")).firstMatch.exists, "Resume did not open the session")
    }

    /// Train's week: a day's name opens its options.
    func testWeekList() throws {
        let app = launch(["-PMScreen", "trainweek"])
        let fri = app.buttons["week-fri"].firstMatch
        XCTAssertTrue(fri.waitForExistence(timeout: 8), "no days on Train's week")
        shot(app, "week")
        fri.tap()
        sleep(1)
        shot(app, "week-day")
        XCTAssertFalse(fri.isHittable, "a day's name did not open its options")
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
        XCTAssertTrue(app.buttons["settings-fuel"].waitForExistence(timeout: 3), "tab bar tap did not open Fuel after a skip")
    }
}

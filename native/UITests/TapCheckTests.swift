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

    /// A finger on the middle of it, whatever the test runner thinks lies over it: what happens is checked.
    private func press(_ e: XCUIElement) { e.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap() }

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

    /// Train's plan: a swipe brings the next kind without leaving Train, a tap turns the
    /// card over to its lifts, which are changed there, and Resume opens the session.
    func testTodayPlan() throws {
        let app = launch(["-PMScreen", "train"])
        let lift = app.buttons["card-strength"].firstMatch, cardio = app.buttons["card-run"].firstMatch
        XCTAssertTrue(lift.waitForExistence(timeout: 8), "no Strength on Train")
        let row = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Back Squat'")).firstMatch
        XCTAssertFalse(row.exists, "the lifts show before the card is turned over")
        // A finger's stroke across the card.
        drag(app, from: 0.8, to: 0.2, y: 0.62)
        sleep(1)
        shot(app, "plan-swiped")
        XCTAssertTrue(app.buttons["settings-train"].isHittable, "a swipe on the plan left Train")
        XCTAssertTrue(cardio.isSelected, "the swipe did not bring Cardio")
        XCTAssertTrue(app.buttons["Rower"].firstMatch.isHittable, "Cardio's machines do not show")
        drag(app, from: 0.2, to: 0.8, y: 0.62)
        sleep(1)
        XCTAssertTrue(lift.isSelected, "a swipe back did not bring Strength")
        lift.tap()
        sleep(1)
        shot(app, "plan-back")
        XCTAssertTrue(row.exists, "a tap did not turn the card over to its lifts")
        let third = app.buttons["back-lift-2"].firstMatch
        press(third)
        sleep(1)
        let more = app.buttons["One set more of Barbell Row"].firstMatch
        XCTAssertTrue(more.exists, "a lift's row did not open")
        press(more)
        sleep(1)
        shot(app, "plan-back-edit")
        XCTAssertTrue(third.label.contains("4 \u{00D7}"), "no set added: \(third.label)")
        press(app.buttons["Remove Barbell Row"].firstMatch)
        sleep(1)
        shot(app, "plan-back-removed")
        XCTAssertFalse(third.label.contains("Barbell Row"), "the lift is still there")
        app.buttons["Undo"].firstMatch.tap()
        sleep(1)
        XCTAssertTrue(third.label.contains("Barbell Row"), "Undo did not bring it back")
        // One more lift: picked from the list, and in view on the card.
        press(app.buttons["Add a lift"].firstMatch)
        sleep(2)
        shot(app, "plan-back-add")
        let field = app.textFields.firstMatch
        XCTAssertTrue(field.exists, "Add a lift opened nothing")
        field.tap(); field.typeText("Plank")
        sleep(1)
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Plank'")).firstMatch.tap()
        sleep(2)
        shot(app, "plan-back-added")
        XCTAssertTrue(app.buttons["back-lift-4"].firstMatch.label.hasPrefix("Plank"), "the lift was not added to the card")
        press(app.buttons["Turn the card back"].firstMatch)
        sleep(1)
        XCTAssertFalse(row.exists, "the card did not turn back")
        press(app.buttons["Resume, Full body"].firstMatch)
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
        // Today's card: its name alone, then a tap turns it over to its lifts.
        let card = app.buttons["card-1"].firstMatch
        XCTAssertFalse(card.label.contains("Back Squat"), "the week's card lists its lifts before a tap")
        card.tap()
        sleep(1)
        shot(app, "week-card")
        XCTAssertTrue(app.buttons["back-lift-0"].firstMatch.exists, "a tap did not turn the card over to its lifts")
        press(app.buttons["Turn the card back"].firstMatch)
        sleep(1)
        XCTAssertFalse(app.buttons["back-lift-0"].firstMatch.exists, "Back did not turn the card back")
        // Monday's, done: what was logged.
        drag(app, from: 0.3, to: 0.85, y: 0.62)
        sleep(1)
        press(app.buttons["card-0"].firstMatch)
        sleep(1)
        shot(app, "week-done")
        let did = app.buttons["back-lift-0"].firstMatch
        XCTAssertTrue(did.exists && did.label.contains("kg"), "a done card does not show what you did")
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
        // On the set rows, then on the figure: the stroke moves the cards from either.
        let second = app.buttons["Log set 1 of Barbell Row"].firstMatch
        drag(app, from: 0.85, to: 0.15, y: 0.62)
        sleep(1)
        shot(app, "lift-swiped")
        let onRows = second.waitForExistence(timeout: 3) && second.isHittable
        XCTAssertTrue(onRows, "a swipe on the set rows did not bring the next lift")
        if !onRows {
            drag(app, from: 0.85, to: 0.15, y: 0.4)
            sleep(1)
            shot(app, "lift-swiped-figure")
            XCTAssertTrue(second.isHittable, "a swipe on the figure did not bring it either")
        }
        // Held on its reps, the set goes, and letting go does not open the wheel.
        let reps = app.buttons.matching(identifier: "set-reps-1-2").firstMatch
        XCTAssertTrue(reps.isHittable, "no third set on the second lift")
        reps.press(forDuration: 1.3)
        sleep(1)
        shot(app, "lift-held")
        XCTAssertTrue(app.buttons["Undo"].firstMatch.exists, "holding a set did not delete it")
        XCTAssertFalse(app.buttons.matching(identifier: "set-reps-1-2").firstMatch.exists, "the held set is still there")
    }

    /// A weight the plates can't make: typed on the wheel, into this set and the ones after it.
    func testTypedWeight() throws {
        let app = launch(["-PMScreen", "loglong"])
        let load = app.buttons.matching(identifier: "set-load-0-0").firstMatch
        XCTAssertTrue(load.waitForExistence(timeout: 8), "no weight on the first set")
        press(load)
        let type = app.buttons["Type it"].firstMatch
        XCTAssertTrue(type.waitForExistence(timeout: 4), "no Type it on the weight wheel")
        press(type)
        let box = app.textFields["wheel-typed"].firstMatch
        XCTAssertTrue(box.waitForExistence(timeout: 4), "no box to type in")
        sleep(1)
        box.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 6) + "41.3")
        shot(app, "weight-typed")
        press(app.buttons["Use 41.3 kg"].firstMatch)
        sleep(1)
        shot(app, "weight-used")
        for i in 0..<2 {
            XCTAssertEqual(app.buttons.matching(identifier: "set-load-0-\(i)").firstMatch.value as? String, "41.3 kilograms", "set \(i + 1) did not take the typed weight")
        }
    }

    /// The same swipe with the hold to delete switched off: tells whether the hold is what stops it.
    func testLiftSwipeWithoutHold() throws {
        let app = launch(["-PMScreen", "loglong", "-PMNoHold", "YES"])
        XCTAssertTrue(app.buttons["Log set 1 of Lat Pulldown"].firstMatch.waitForExistence(timeout: 8), "no lift card")
        drag(app, from: 0.85, to: 0.15, y: 0.62)
        sleep(1)
        XCTAssertTrue(app.buttons["Log set 1 of Barbell Row"].firstMatch.isHittable, "no swipe from a tick even without the hold")
        drag(app, from: 0.55, to: 0.15, y: 0.62)
        sleep(1)
        shot(app, "lift-nohold")
        XCTAssertFalse(app.buttons["Log set 1 of Barbell Row"].firstMatch.isHittable, "no swipe from the reps even without the hold")
    }

    /// A finger's stroke across the screen, at a height (all as parts of the screen).
    private func drag(_ app: XCUIApplication, from a: CGFloat, to b: CGFloat, y: CGFloat) {
        app.coordinate(withNormalizedOffset: CGVector(dx: a, dy: y))
            .press(forDuration: 0.02, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: b, dy: y)), withVelocity: .fast, thenHoldForDuration: 0)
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

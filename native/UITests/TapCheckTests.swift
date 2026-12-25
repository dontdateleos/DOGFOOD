import XCTest

/* Real taps on the simulator (scheme TapCheck, CI job taps): the tab bar, a page's button, and
   a row, each checked by what it opens. Made-up sample data only (-PMSample). */
final class TapCheckTests: XCTestCase {
    private func launch(_ extra: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-PMSample", "YES", "-PMNow", "2026-06-17T07:30:00+10:00", "-PMTimeZone", "Australia/Brisbane", "-PMTheme", extra.contains("-PMTheme") ? extra[extra.firstIndex(of: "-PMTheme")! + 1] : "black"] + extra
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
        // A page's own button: Plan my week opens its sheet over the tab.
        app.buttons["Plan my week"].firstMatch.tap()
        sleep(1)
        shot(app, "after-tap-plan-week")
        XCTAssertTrue(app.buttons["Make my week"].firstMatch.waitForExistence(timeout: 3), "page button did nothing")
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

    private func button(_ app: XCUIApplication, _ start: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", start)).firstMatch
    }
    /// What the system calls the things with that label, for a failure's message: "not a button" and "not there" differ.
    private func kinds(_ app: XCUIApplication, _ start: String) -> String {
        let all = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", start)).allElementsBoundByIndex
        return all.isEmpty ? "nothing has that label" : all.prefix(6).map { "type \($0.elementType.rawValue) \"\($0.label)\"" }.joined(separator: "; ")
    }

    /// A typed meal: one food made bigger, a new food sized, then the lot logged.
    func testTypedMeal() throws {
        let app = launch(["-PMScreen", "mealtype"])
        let log = app.buttons.matching(NSPredicate(format: "label MATCHES 'Log [0-9,]+ calories'")).firstMatch
        XCTAssertTrue(log.waitForExistence(timeout: 8), "a typed meal has no Log button")
        let before = log.label
        press(button(app, "More of "))
        sleep(1)
        shot(app, "meal-more")
        XCTAssertNotEqual(log.label, before, "plus did not change the calories")
        press(button(app, "Less of "))
        sleep(1)
        XCTAssertEqual(log.label, before, "minus did not take it back")
        for _ in 0..<3 where !log.isHittable { app.swipeUp(velocity: .slow); sleep(1) }
        press(log)
        sleep(2)
        shot(app, "meal-logged")
        XCTAssertFalse(log.exists, "Log did not log the meal")
    }

    /// Fuel's cards: Protein opens in place, Back closes it.
    func testFuelCard() throws {
        let app = launch(["-PMScreen", "fuel"])
        let card = button(app, "Protein")
        XCTAssertTrue(card.waitForExistence(timeout: 8), "no Protein card on Fuel: \(kinds(app, "Protein"))")
        press(card)
        sleep(1)
        shot(app, "fuel-protein")
        XCTAssertTrue(app.buttons["Log a meal"].firstMatch.exists, "Protein did not open")
        press(app.buttons["Back"].firstMatch)
        sleep(1)
        XCTAssertFalse(app.buttons["Back"].firstMatch.exists, "Back did not close the card")
    }

    /// Recover's Tonight: it opens in place, and the bedtime follows a drag on its rail.
    func testBedtime() throws {
        let app = launch(["-PMScreen", "recover"])
        let card = button(app, "Tonight, bed by")
        XCTAssertTrue(card.waitForExistence(timeout: 8), "no Tonight card on Recover: \(kinds(app, "Tonight, bed by"))")
        for _ in 0..<3 where !card.isHittable { app.swipeUp(velocity: .slow); sleep(1) }
        press(card)
        sleep(1)
        let rail = app.descendants(matching: .any)["Bedtime"].firstMatch
        XCTAssertTrue(rail.waitForExistence(timeout: 3), "Tonight did not open on its bedtime")
        let was = rail.value as? String
        rail.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            .press(forDuration: 0.1, thenDragTo: rail.coordinate(withNormalizedOffset: CGVector(dx: 0.25, dy: 0.5)))
        sleep(1)
        shot(app, "bedtime-dragged")
        XCTAssertTrue(app.buttons["settings-recover"].exists, "the drag left Recover")
        XCTAssertNotEqual(rail.value as? String, was, "the bedtime did not follow the drag")
    }

    /// The check-in: Yes opens the questions, Done closes it.
    func testCheckIn() throws {
        let app = launch(["-PMScreen", "checkin"])
        let yes = app.buttons["Yes, something is off"].firstMatch
        XCTAssertTrue(yes.waitForExistence(timeout: 8), "the check-in does not ask its one question")
        XCTAssertTrue(app.buttons["No, all normal"].firstMatch.exists, "no way to say all is normal")
        press(yes)
        sleep(1)
        shot(app, "checkin-yes")
        let done = app.buttons["Done"].firstMatch
        XCTAssertTrue(done.exists, "Yes did not open the questions")
        for _ in 0..<3 where !done.isHittable { app.swipeUp(velocity: .slow); sleep(1) }
        press(done)
        sleep(4)
        shot(app, "checkin-done")
        XCTAssertFalse(done.exists, "Done did not close the check-in")
    }

    /// Plan's goal: the card opens in place, Change goal asks what you want, a pick moves on.
    func testChangeGoal() throws {
        let app = launch(["-PMScreen", "build"])
        let card = button(app, "Goal, ")
        XCTAssertTrue(card.waitForExistence(timeout: 8), "no Goal card on Plan: \(kinds(app, "Goal, "))")
        for _ in 0..<3 where !card.isHittable { app.swipeUp(velocity: .slow); sleep(1) }
        press(card)
        sleep(1)
        let change = app.buttons["Change goal"].firstMatch
        XCTAssertTrue(change.exists, "the Goal card did not open")
        press(change)
        sleep(2)
        shot(app, "goal-want")
        let fit = button(app, "Just stay fit")
        XCTAssertTrue(fit.exists, "Change goal does not ask what you want")
        press(fit)
        sleep(1)
        shot(app, "goal-picked")
        XCTAssertTrue(button(app, "Type, Just stay fit").exists, "the pick did not reach the goal")
    }

    /// History at the foot of Train's week: every session, and back again.
    func testHistory() throws {
        let app = launch(["-PMScreen", "history"])
        let all = app.buttons["All sessions"].firstMatch
        XCTAssertTrue(all.waitForExistence(timeout: 8), "no All sessions on Train's week")
        sleep(2)
        for _ in 0..<4 where !all.isHittable { app.swipeUp(velocity: .slow); sleep(1) }
        press(all)
        sleep(2)
        shot(app, "history-all")
        XCTAssertFalse(all.isHittable, "All sessions opened nothing")
    }

    /// Muscles: a muscle at no sets says why on a tap.
    func testMuscleWhy() throws {
        let app = launch(["-PMScreen", "muscles"])
        let chest = button(app, "Chest")
        XCTAssertTrue(chest.waitForExistence(timeout: 8), "Chest cannot be tapped")
        press(chest)
        sleep(1)
        shot(app, "muscle-why")
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'A full set from'")).firstMatch.exists, "a tap did not say why")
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

    /// Apple's own accessibility audit on every page, in both themes: missing labels, small tap areas, weak
    /// contrast, cut-off text. Every finding is printed as "AUDIT page theme | kind | label | frame", for the job's log.
    func testAccessibilityAudit() throws {
        continueAfterFailure = true
        let pages = ["train", "trainweek", "history", "log", "loglifts", "quicklog", "fuel", "fuelprotein", "fuelweek", "mealtype", "water", "recover", "recoversleep",
                     "recovermore", "recoverweek", "checkin", "why", "injurylog", "build", "planmid", "goaledit", "program", "block", "track", "muscles", "metric",
                     "lift", "settings", "sections", "coach", "paywall"]
        for theme in ["black", "white"] {
            for page in pages {
                let app = launch(["-PMScreen", page, "-PMTheme", theme])
                sleep(3)
                var seen = Set<String>()
                do {
                    try app.performAccessibilityAudit { i in
                        let e = i.element, f = e?.frame ?? .zero
                        let line = "AUDIT \(page) \(theme) | \(i.compactDescription) | \(e?.label.prefix(60) ?? "-") | \(Int(f.minX)),\(Int(f.minY)) \(Int(f.width))x\(Int(f.height))"
                        if seen.insert(line).inserted { print(line) }
                        return true
                    }
                    print("AUDIT \(page) \(theme) done, \(seen.count)")
                } catch { print("AUDIT \(page) \(theme) could not run: \(error)") }
                app.terminate()
            }
        }
    }
}

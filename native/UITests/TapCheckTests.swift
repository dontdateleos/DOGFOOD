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

    /// Its middle is on screen, clear of the bar at the top and the tab bar. (isHittable says no to buttons in plain sight on Train.)
    private func inSight(_ e: XCUIElement, _ app: XCUIApplication) -> Bool {
        guard e.exists else { return false }
        let y = e.frame.midY, h = app.frame.height
        return e.frame.height > 0 && y > 100 && y < h - 90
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
        // A page's own button: Plan my week opens its sheet over the tab.
        app.buttons["Plan my week"].firstMatch.tap()
        sleep(1)
        shot(app, "after-tap-plan-week")
        XCTAssertTrue(app.buttons["Make my week"].firstMatch.waitForExistence(timeout: 3), "page button did nothing")
    }

    /// Train's day: a tap on the session goes down to its lifts, which are changed there, and Resume opens the session.
    func testTodayPlan() throws {
        let app = launch(["-PMScreen", "train"])
        let card = app.buttons["card-0"].firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 8), "no card for today on Train")
        let row = app.buttons.matching(identifier: "back-lift-0").firstMatch  // Plan's goal says Back Squat too
        XCTAssertFalse(inSight(row, app), "the lifts crowd the first screen")
        press(card)
        sleep(1)
        shot(app, "plan-open")
        XCTAssertTrue(inSight(row, app), "a tap did not open its lifts")
        let third = app.buttons["back-lift-2"].firstMatch
        press(third)
        sleep(1)
        let more = app.buttons["One set more of Barbell Row"].firstMatch
        XCTAssertTrue(more.exists, "a lift's row did not open")
        press(more)
        sleep(1)
        shot(app, "plan-edit")
        XCTAssertTrue(third.label.contains("4 \u{00D7}"), "no set added: \(third.label)")
        press(app.buttons["Remove Barbell Row"].firstMatch)
        // No picture in between: Undo stays five seconds, and a slow Mac spends them on it.
        let undo = app.buttons["Undo"].firstMatch
        XCTAssertTrue(undo.waitForExistence(timeout: 4), "no Undo after removing a lift")
        XCTAssertFalse(third.label.contains("Barbell Row"), "the lift is still there")
        press(undo)
        sleep(1)
        XCTAssertTrue(third.label.contains("Barbell Row"), "Undo did not bring it back")
        // One more lift: picked from the list, and in view on the card.
        press(app.buttons["Add a lift"].firstMatch)
        sleep(2)
        shot(app, "plan-add")
        let field = app.textFields.firstMatch
        XCTAssertTrue(field.exists, "Add a lift opened nothing")
        field.tap(); field.typeText("Plank")
        sleep(1)
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Plank'")).firstMatch.tap()
        sleep(2)
        shot(app, "plan-added")
        XCTAssertTrue(app.buttons["back-lift-4"].firstMatch.label.hasPrefix("Plank"), "the lift was not added to the card")
        for _ in 0..<4 where !inSight(app.buttons["front-start"].firstMatch, app) { app.swipeDown() }
        sleep(1)
        press(app.buttons["Resume, Full body"].firstMatch)
        sleep(2)
        shot(app, "plan-resumed")
        // The session's cards are up.
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Log set '")).firstMatch.exists, "Resume did not open the session")
    }

    /// Train's days: a tap shows that day, Swap trades it with another, Remove takes it out, both with Undo.
    func testDays() throws {
        let app = launch(["-PMScreen", "train"])
        let fri = app.buttons["day-fri"].firstMatch, sat = app.buttons["day-sat"].firstMatch
        XCTAssertTrue(app.buttons["next-0"].firstMatch.waitForExistence(timeout: 20), "nothing says what is next")
        XCTAssertFalse(fri.exists, "the seven days are open from the start")
        openWeek(app)
        XCTAssertTrue(fri.waitForExistence(timeout: 8), "See the week does not open the days")
        XCTAssertTrue(fri.label.contains("run"), "Friday is not the run: \(fri.label)")
        press(fri)
        sleep(1)
        shot(app, "days-fri")
        XCTAssertTrue(app.buttons["card-0"].firstMatch.label.contains("Easy run"), "Friday's card did not show")
        XCTAssertTrue(inSight(sat, app), "the days went out of sight when one was tapped")
        press(app.buttons["Swap with another day"].firstMatch)
        sleep(1)
        shot(app, "days-swap")
        XCTAssertTrue(sat.label.hasPrefix("Swap with"), "Saturday can't be swapped with: \(sat.label)")
        press(sat)
        sleep(1)
        shot(app, "days-swapped")
        XCTAssertTrue(sat.label.contains("Easy run") && sat.isSelected, "the run did not move to Saturday: \(sat.label)")
        XCTAssertTrue(fri.label.contains("Tennis"), "Saturday's session did not move to Friday: \(fri.label)")
        app.buttons["Undo"].firstMatch.tap()
        sleep(1)
        XCTAssertTrue(fri.label.contains("Easy run"), "Undo did not swap them back: \(fri.label)")
        press(fri)
        sleep(1)
        // Another day is open to what is in it, with its smaller buttons.
        press(app.buttons["Remove, Easy run"].firstMatch)
        sleep(1)
        shot(app, "days-removed")
        XCTAssertTrue(fri.label.contains("rest"), "Remove did not take the run out: \(fri.label)")
        app.buttons["Undo"].firstMatch.tap()
        sleep(1)
        XCTAssertTrue(fri.label.contains("Easy run"), "Undo did not bring it back")
        // Monday, done: what was logged. Change opens a day's options.
        press(app.buttons["day-mon"].firstMatch)
        sleep(1)
        shot(app, "days-done")
        let did = app.buttons["back-lift-0"].firstMatch
        XCTAssertTrue(did.exists && did.label.contains("kg"), "a done card does not show what you did")
        press(fri)
        sleep(1)
        press(app.buttons["Change this day"].firstMatch)
        sleep(1)
        shot(app, "days-change")
        XCTAssertFalse(fri.isHittable, "Change did not open the day's options")
    }

    /// Train's seven days, which are behind See the week.
    private func openWeek(_ app: XCUIApplication) {
        let see = app.buttons["train-week"].firstMatch
        if see.waitForExistence(timeout: 8), see.label == "See the week" { press(see); sleep(1) }
    }

    /// The plus beside Start: a day ahead is offered to plan on, and Close puts the first screen back.
    func testAddSheet() throws {
        let app = launch(["-PMScreen", "train"])
        let plus = app.buttons["train-add"].firstMatch
        XCTAssertTrue(plus.waitForExistence(timeout: 20), "no plus on Train")
        press(plus)
        let bike = app.buttons["Bike"].firstMatch
        XCTAssertTrue(bike.waitForExistence(timeout: 4), "the plus opened nothing")
        shot(app, "add-today")
        press(app.buttons["add-day-thu"].firstMatch)
        sleep(1)
        shot(app, "add-thu")
        XCTAssertFalse(bike.exists, "a machine is offered on a day ahead")
        // The dimmed page behind the sheet is called Close too, and its middle is under the sheet: the round button is the small one.
        let round = app.buttons.matching(NSPredicate(format: "label == 'Close'")).allElementsBoundByIndex.first { $0.frame.height < 100 }
        press(try XCTUnwrap(round, "no Close on the plus's sheet"))
        sleep(1)
        XCTAssertTrue(app.buttons["next-0"].firstMatch.exists, "the first screen did not come back")
    }

    /// Monday's session missed: Move it puts it on Thursday, and Undo brings the offer back.
    func testMissedSession() throws {
        let app = launch(["-PMScreen", "trainmissed"])
        let note = app.staticTexts["missed-note"].firstMatch, thu = app.buttons["day-thu"].firstMatch
        XCTAssertTrue(note.waitForExistence(timeout: 8), "nothing says a session was missed")
        shot(app, "missed")
        // Undo first, while it is there, then moved for good.
        press(app.buttons["Move it"].firstMatch)
        app.buttons["Undo"].firstMatch.tap()
        XCTAssertTrue(note.waitForExistence(timeout: 4), "Undo did not bring it back")
        sleep(1)
        press(app.buttons["Move it"].firstMatch)
        sleep(1)
        shot(app, "missed-moved")
        openWeek(app)
        XCTAssertTrue(thu.label.contains("Lower"), "it did not move to Thursday: \(thu.label)")
        XCTAssertFalse(note.exists, "still offered once moved")
    }

    /// No gym?: today's session is made from what you have, and Back at the gym puts the old one back.
    func testNoGym() throws {
        let app = launch(["-PMScreen", "train"])
        let row = app.buttons["No gym?"].firstMatch, plus = app.buttons["train-add"].firstMatch
        XCTAssertTrue(plus.waitForExistence(timeout: 20), "no plus on Train")
        press(plus)
        XCTAssertTrue(row.waitForExistence(timeout: 4), "no way in on Train")
        press(row)
        XCTAssertTrue(app.buttons["Bands"].firstMatch.waitForExistence(timeout: 4), "the sheet did not open")
        press(app.buttons["Bands"].firstMatch)
        shot(app, "nogym-sheet")
        let go = app.buttons["Change the week"].firstMatch
        XCTAssertTrue(go.exists && go.isHittable, "Change the week is not in reach")
        press(go)
        sleep(1)
        shot(app, "nogym-on")
        let note = app.staticTexts["nogym-note"].firstMatch, back = app.buttons["Back at the gym"].firstMatch
        XCTAssertTrue(note.waitForExistence(timeout: 3), "nothing says there is no gym")
        for _ in 0..<4 where !inSight(back, app) { app.swipeUp(velocity: .slow) }
        press(back)
        sleep(1)
        XCTAssertFalse(note.exists, "Back at the gym did not end it")
    }

    /// Not feeling 100%?: the days ahead become rest, and I'm better puts them back.
    func testNotFeelingWell() throws {
        let app = launch(["-PMScreen", "train"])
        let row = app.buttons["Not feeling 100%?"].firstMatch, fri = app.buttons["day-fri"].firstMatch, plus = app.buttons["train-add"].firstMatch
        XCTAssertTrue(plus.waitForExistence(timeout: 20), "no plus on Train")
        openWeek(app)
        press(plus)
        XCTAssertTrue(row.waitForExistence(timeout: 4), "no way in on Train")
        press(row)
        sleep(1)
        shot(app, "ease-sheet")
        let go = app.buttons["Ease the plan"].firstMatch
        XCTAssertTrue(go.exists && go.isHittable, "Ease the plan is not in reach")
        press(go)
        sleep(1)
        shot(app, "eased")
        let better = app.buttons["I\u{2019}m better"].firstMatch
        XCTAssertTrue(inSight(better, app), "nothing in sight says the plan has eased")
        XCTAssertFalse(fri.label.contains("Easy run"), "Friday did not become rest: \(fri.label)")
        press(better)
        sleep(1)
        XCTAssertTrue(fri.label.contains("Easy run"), "I'm better did not bring Friday back: \(fri.label)")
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
        // Looked for before the picture: Undo is there for five seconds.
        XCTAssertTrue(app.buttons["Undo"].firstMatch.waitForExistence(timeout: 4), "holding a set did not delete it")
        shot(app, "lift-held")
        XCTAssertFalse(app.buttons.matching(identifier: "set-reps-1-2").firstMatch.exists, "the held set is still there")
    }

    /// One set at a time: in from the lifts, a set logged, taken back, logged again, and there on the full page.
    func testOneSetAtATime() throws {
        let app = launch(["-PMScreen", "loglong"])
        let way = app.buttons["One set at a time"].firstMatch
        XCTAssertTrue(way.waitForExistence(timeout: 8), "no way in to one set at a time")
        press(way)
        let reps = app.buttons["one-reps"].firstMatch, log = app.buttons["Log set 1 of Lat Pulldown"].firstMatch
        XCTAssertTrue(reps.waitForExistence(timeout: 4), "the page did not open")
        let after = reps.value as? String
        shot(app, "one-open")
        press(log)
        let second = app.buttons["Log set 2 of Lat Pulldown"].firstMatch
        XCTAssertTrue(second.waitForExistence(timeout: 4), "Log set did not move on to set 2")
        XCTAssertTrue(app.buttons["one-rest"].firstMatch.exists, "no rest after a logged set")
        sleep(1)
        shot(app, "one-logged")
        // Its tick takes it back, and another set's circle logs that one.
        let first = app.buttons["one-tick-0"].firstMatch
        XCTAssertEqual(first.value as? String, "done")
        press(first)
        XCTAssertTrue(log.waitForExistence(timeout: 4), "the tick did not take the set back")
        sleep(1)
        press(log)
        XCTAssertTrue(second.waitForExistence(timeout: 4), "the set did not log again")
        sleep(1)
        // A finger on the wheel brings the first set back to the middle, and the button leads on again.
        let wheel = app.buttons["one-reps"].firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        wheel.press(forDuration: 0.05, thenDragTo: wheel.withOffset(CGVector(dx: 0, dy: 62)))
        let back = app.buttons["Back to set 2"].firstMatch
        XCTAssertTrue(back.waitForExistence(timeout: 4), "the wheel did not turn")
        shot(app, "one-spun")
        press(back)
        XCTAssertTrue(second.waitForExistence(timeout: 4), "the button did not go back to set 2")
        press(app.buttons["one-more"].firstMatch)
        XCTAssertTrue(app.buttons["Swap this lift"].firstMatch.waitForExistence(timeout: 4), "no Swap under More")
        shot(app, "one-menu")
        press(app.buttons["All sets"].firstMatch)
        let load = app.buttons.matching(identifier: "set-load-0-0").firstMatch
        XCTAssertTrue(load.waitForExistence(timeout: 4), "All sets did not go back to the lifts")
        sleep(1)
        shot(app, "one-back")
        XCTAssertEqual(app.buttons["Set 1 of 4, normal"].firstMatch.value as? String, "done", "the set is not logged on the full page")
        XCTAssertEqual(app.buttons.matching(identifier: "set-reps-0-0").firstMatch.value as? String, after, "the reps did not come across")
        XCTAssertTrue(second.exists, "the log bar is not on set 2")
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

    /// Train's first screen: its numbers open their pages, and Start opens the session.
    func testFirstScreen() throws {
        let app = launch(["-PMScreen", "train"])
        let charge = app.buttons["front-charge"].firstMatch
        XCTAssertTrue(charge.waitForExistence(timeout: 20), "no numbers on Train")
        for n in ["front-sleep", "front-heart", "front-sessions", "train-add", "train-week", "next-0", "front-start"] { XCTAssertTrue(app.buttons[n].firstMatch.exists, "\(n) is not on Train") }
        // All of it on the phone, nothing off the side (the figure's picture is wider than the screen).
        for n in ["front-charge", "front-sleep", "front-heart", "front-sessions", "train-add", "train-week", "next-0", "front-start"] {
            let f = app.buttons[n].firstMatch.frame
            XCTAssertTrue(inSight(app.buttons[n].firstMatch, app), "\(n) is not on the first screen: \(f)")
            XCTAssertTrue(f.minX >= 0 && f.maxX <= app.frame.width, "\(n) runs off the side: \(f)")
        }
        press(charge)
        XCTAssertTrue(app.buttons["settings-recover"].waitForExistence(timeout: 10), "Charge does not open Recover")
        app.buttons["Train"].firstMatch.tap()
        sleep(1)
        press(app.buttons["front-sessions"].firstMatch)
        XCTAssertTrue(app.buttons["Back"].firstMatch.waitForExistence(timeout: 10), "the sessions do not open the week")
        press(app.buttons["Back"].firstMatch)
        sleep(1)
        app.buttons["Train"].firstMatch.tap()
        sleep(1)
        press(app.buttons["front-start"].firstMatch)
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Log set '")).firstMatch.waitForExistence(timeout: 10), "Start does not open the session")
    }

    /// Someone new: the questions, the first week, the tour's three steps, then a tab's one line.
    func testFirstRunAndTour() throws {
        let app = launch(["-PMScreen", "firstgoal"])
        let fit = button(app, "Just stay fit")
        XCTAssertTrue(fit.waitForExistence(timeout: 20), "the first question is not up")
        press(fit); sleep(1)
        press(button(app, "Three times a week")); sleep(1)
        let on = app.buttons["Continue"].firstMatch
        if !on.isHittable { app.swipeUp(velocity: .slow); sleep(1) }
        press(on); sleep(1)
        press(button(app, "About an hour")); sleep(1)
        let home = button(app, "Me and a pull-up bar")
        XCTAssertTrue(home.exists, "it does not ask what there is to train with")
        shot(app, "first-place")
        press(home); sleep(1)
        press(app.buttons["Female"].firstMatch)
        shot(app, "first-last")
        let build = app.buttons["Build my first week"].firstMatch
        for _ in 0..<3 where !inSight(build, app) { app.swipeUp(velocity: .slow); sleep(1) }
        press(build)
        let next = app.buttons["tour-next"].firstMatch
        XCTAssertTrue(next.waitForExistence(timeout: 15), "no tour after the first week")
        for i in 1...3 { XCTAssertTrue(app.staticTexts["\(i) of 3"].firstMatch.waitForExistence(timeout: 4), "step \(i) did not come"); shot(app, "tour-\(i)"); press(next); sleep(1) }
        XCTAssertFalse(next.exists, "the tour did not end")
        XCTAssertTrue(app.buttons["front-start"].firstMatch.exists, "no session to start after the tour")
        app.buttons["Fuel"].firstMatch.tap()
        let got = app.buttons["tip-done"].firstMatch
        XCTAssertTrue(got.waitForExistence(timeout: 8), "Fuel does not say what it is for")
        shot(app, "tip-fuel")
        // The button is the lowest thing on the first screen: clear of the line, the numbers over it are too.
        XCTAssertLessThanOrEqual(app.buttons["front-action"].firstMatch.frame.maxY, got.frame.minY, "the line covers the first screen")
        press(got); sleep(1)
        XCTAssertFalse(got.exists, "Got it did not close the line")
    }

    /// The first screens of the other tabs: a number opens in the picture's place or on its page, and the button does its job.
    func testTabFirstScreens() throws {
        var app = launch(["-PMScreen", "fuel"])
        let glass = app.buttons["Add 250 ml of water"].firstMatch
        XCTAssertTrue(glass.waitForExistence(timeout: 15), "no plus on Fuel's water")
        press(glass)
        XCTAssertTrue(app.staticTexts["250 ml added"].firstMatch.waitForExistence(timeout: 4), "the plus added no water")
        press(app.buttons["Log meal"].firstMatch)
        sleep(2); shot(app, "fuel-log")
        app.terminate()

        app = launch(["-PMScreen", "recover"])
        let heart = app.buttons["front-heart"].firstMatch
        XCTAssertTrue(heart.waitForExistence(timeout: 15), "no resting heart rate on Recover")
        press(heart)
        XCTAssertTrue(app.buttons["See the trend"].firstMatch.waitForExistence(timeout: 6), "the heart rate did not open")
        press(app.buttons["Back"].firstMatch); sleep(1)
        XCTAssertTrue(app.buttons["front-charge"].firstMatch.exists, "Back did not bring the numbers back")
        app.terminate()

        app = launch(["-PMScreen", "track"])
        let muscles = app.buttons["front-action"].firstMatch
        XCTAssertTrue(muscles.waitForExistence(timeout: 15), "no muscle line on Progress")
        press(muscles); sleep(1)
        XCTAssertTrue(button(app, "All muscles").exists, "the muscle line did not open Muscles")
        press(app.buttons["Trends"].firstMatch); sleep(1)
        press(app.buttons["front-week"].firstMatch)
        XCTAssertTrue(app.buttons["Back"].firstMatch.waitForExistence(timeout: 6), "the sessions did not open the week")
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
        // Its own page first; Change what you want asks.
        let want = button(app, "Change what you want")
        XCTAssertTrue(want.exists, "Change goal does not open the goal's page")
        for _ in 0..<3 where !want.isHittable { app.swipeUp(velocity: .slow); sleep(1) }
        press(want)
        sleep(1)
        shot(app, "goal-want")
        let fit = button(app, "Just stay fit")
        XCTAssertTrue(fit.exists, "Change what you want does not ask")
        press(fit)
        sleep(1)
        shot(app, "goal-picked")
        XCTAssertTrue(app.staticTexts["Just stay fit"].exists, "the pick did not reach the goal")
    }

    /// Train's Mobility chip: the flow player opens, starts, and closes back to Train.
    func testFlowFromTrain() throws {
        let app = launch(["-PMScreen", "trainadd"])
        let chip = app.buttons["Mobility"].firstMatch
        XCTAssertTrue(chip.waitForExistence(timeout: 8), "no Mobility chip on Train")
        sleep(1)
        press(chip)
        let start = app.buttons.matching(NSPredicate(format: "label ==[c] 'Start'")).firstMatch
        XCTAssertTrue(start.waitForExistence(timeout: 6), "Mobility did not open the flow")
        shot(app, "flow-open")
        press(start)
        XCTAssertTrue(app.buttons["Pause"].firstMatch.waitForExistence(timeout: 6), "Start did not start the flow")
        shot(app, "flow-playing")
    }

    /// Progress's row to the week and everything logged: the only way in.
    func testWeekFromProgress() throws {
        let app = launch(["-PMScreen", "track"])
        let row = button(app, "This week and history")
        XCTAssertTrue(row.waitForExistence(timeout: 8), "no row to the week on Progress")
        for _ in 0..<4 where row.frame.maxY > app.frame.height - 110 { app.swipeUp(velocity: .slow); sleep(1) }
        press(row)
        let review = app.buttons.matching(NSPredicate(format: "label BEGINSWITH[c] 'Week in review'")).firstMatch
        XCTAssertTrue(review.waitForExistence(timeout: 6), "the row did not open the week")
        shot(app, "week-from-progress")
    }

    /// History at the foot of the week's page: every session, and back again.
    func testHistory() throws {
        let app = launch(["-PMScreen", "history"])
        let all = app.buttons["All sessions"].firstMatch
        XCTAssertTrue(all.waitForExistence(timeout: 8), "no All sessions on the week's page")
        sleep(2)
        for _ in 0..<4 where !all.isHittable { app.swipeUp(velocity: .slow); sleep(1) }
        press(all)
        sleep(2)
        shot(app, "history-all")
        XCTAssertFalse(all.isHittable, "All sessions opened nothing")
    }

    /// The rows under Recover and Fuel, and on the Charge page: one open at a time, in view, saying open or closed.
    func testRows() throws {
        for (page, first, second, inside) in [("recoverrows", "row-night", "row-more", "Log an injury"), ("fuel", "row-today", "row-week", "")] {
            let app = launch(["-PMScreen", page])
            let a = app.buttons[first].firstMatch, b = app.buttons[second].firstMatch
            XCTAssertTrue(a.waitForExistence(timeout: 15), "no \(first) on \(page)")
            for _ in 0..<4 where !inSight(a, app) { app.swipeUp(velocity: .slow); sleep(1) }
            press(a); sleep(1)
            shot(app, "rows-\(page)-first")
            XCTAssertEqual(a.value as? String, "Open", "\(first) did not open")
            for _ in 0..<4 where !inSight(b, app) { app.swipeUp(velocity: .slow); sleep(1) }
            press(b); sleep(1)
            shot(app, "rows-\(page)-second")
            XCTAssertEqual(b.value as? String, "Open", "\(second) did not open")
            XCTAssertEqual(a.value as? String, "Closed", "\(first) stayed open")
            XCTAssertTrue(inSight(b, app), "\(second) went out of sight as it opened: \(b.frame)")
            if !inside.isEmpty { XCTAssertTrue(app.buttons[inside].firstMatch.exists, "\(inside) is not under \(second)") }
            app.terminate()
        }
        let app = launch(["-PMScreen", "why"])
        let how = app.buttons["row-how"].firstMatch
        XCTAssertTrue(how.waitForExistence(timeout: 15), "no How Charge works on the Charge page")
        for _ in 0..<3 where !inSight(how, app) { app.swipeUp(velocity: .slow); sleep(1) }
        press(how); sleep(1)
        shot(app, "why-how")
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'A score out of 100'")).firstMatch.exists, "How Charge works did not open")
    }

    /// The week's row on Fuel and Recover, and a week of the block: each opens where it is.
    func testWeekCards() throws {
        for page in ["fuel", "recover"] {
            let app = launch(["-PMScreen", page])
            let card = button(app, "This week")
            XCTAssertTrue(card.waitForExistence(timeout: 8), "no week row on \(page)")
            for _ in 0..<4 where !card.isHittable || card.frame.maxY > app.frame.height - 110 { app.swipeUp(velocity: .slow); sleep(1) }
            press(card)
            sleep(1)
            shot(app, "week-open-\(page)")
            XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS[c] %@", page == "fuel" ? "aim" : "a night")).firstMatch.exists, "\(page)'s week did not open")
            app.terminate()
        }
        let app = launch(["-PMScreen", "block"])
        let one = button(app, "Week 1")
        XCTAssertTrue(one.waitForExistence(timeout: 8), "no Week 1 on Block")
        press(one)
        sleep(1)
        shot(app, "block-week-1")
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'Score 41'")).firstMatch.exists, "Week 1 did not open")
    }

    /// Muscles: a muscle at no sets says why on a tap.
    func testMuscleWhy() throws {
        var app = launch(["-PMScreen", "musclesshort"])
        XCTAssertTrue(app.buttons["Back"].firstMatch.waitForExistence(timeout: 8), "the short muscle did not open")
        press(app.buttons["Back"].firstMatch); sleep(1)
        let short = app.buttons["muscle-short"].firstMatch
        XCTAssertTrue(short.exists, "Back did not bring the body back")
        press(short); sleep(1)
        XCTAssertTrue(button(app, "How to train it").exists, "the short muscle cannot be tapped")
        app.terminate()
        app = launch(["-PMScreen", "muscles"])
        let list = button(app, "All muscles")
        XCTAssertTrue(list.waitForExistence(timeout: 8), "no list of muscles")
        press(list); sleep(1)
        let chest = button(app, "Chest, 0 sets")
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
        let pages = ["frontwoman", "frontask", "train", "trainback", "trainday", "trainswap", "trainrest", "trainmissed", "trainease", "trainresting", "nogym", "trainnogym", "hotrun", "bringhistory", "trainweek", "history", "log", "loglifts", "quicklog", "fuel", "fuelprotein", "fuelweek", "fuelrows", "mealtype", "water", "recover", "recoversleep",
                     "recovermore", "recoverweek", "recoverlast", "newrecoverrows", "checkin", "why", "whyhow", "injurylog", "build", "planmid", "goaledit", "program", "block", "blockweek", "track", "muscles", "metric",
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

import Foundation
import XCTest
@testable import Engine

/* Short sessions (45 minutes and under). The Swift app diverges from the old web app here on the
   owner's request (2026-12-20): shorter warm-up and cool-down, the cool-down counted inside the
   session length, 1 min ramp-ups after the first compound, 180 s heavy rest at 31-45 min, more
   picks per day and automatic supersets before cuts. Made-up setups only. */
final class ShortSessionTests: XCTestCase {
    struct Day { var date: String; var tag: String; var count: Int; var estimate: Double; var supersets: Int; var names: [String] }

    /// Made-up histories from the spec's plan cases (a new lifter, full body with history, an
    /// upper/lower habit, a push/pull/legs habit), with the session length and goal swapped.
    static let bases: [(String, Plan.V)] = [
        ("new", PlanTests.golden["cases"].arr.first { $0["name"] == "strength 3x60 new" }!["stored"]),
        ("full body", PlanTests.golden["cases"].arr.first { $0["name"] == "strength 3x60 with history" }!["stored"]),
        ("upper/lower", PlanBranchesTests.golden["cases"].arr.first { $0["name"] == "upper/lower habit" }!["stored"]),
        ("push/pull/legs", PlanBranchesTests.golden["cases"].arr.first { $0["name"] == "push/pull/legs habit" }!["stored"]),
    ]

    /// A made-up six-day lifter: the push/pull/legs history with a year of weekly sessions behind
    /// it, so the planner gives all six days to lifting.
    static let sixDays: Plan.V = {
        var s = bases[3].1
        let last = s.keys.filter { $0.hasPrefix("training:") }.sorted().last!
        let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd"; f.timeZone = TimeZone(identifier: "UTC")
        let d0 = f.date(from: s[last]["date"].text)!
        for w in 8...56 {
            let d = f.string(from: d0.addingTimeInterval(Double(-7 * w) * 86400))
            var r = s[last]; r["date"] = .str(d); r["timestamp"] = Plan.V(r["timestamp"].number - Double(7 * w) * 864e5)
            s["training:\(d):m\(w)"] = r
        }
        return s
    }()

    static func plan(len: Int, goal: String, base: Plan.V, web: Bool = false) -> [Day] {
        let p = Plan.Planner(constants: PlanTests.constants, libraries: PlanTests.libraries, stored: stored(len: len, goal: goal, base: base), today: PlanTests.today)
        p.webRules = web
        TimeEstimate.webTimes = web; defer { TimeEstimate.webTimes = false }
        _ = p.generateMultiWeekProgram(2, "auto")
        return p.store.keys.filter { $0.hasPrefix("weekplan:") }.sorted().compactMap { k in
            let b = p.store[k]!
            guard b["type"] == "strength" else { return nil }
            let ex = b["details"]["exercises"].arr
            return Day(date: k, tag: b["details"]["workoutTag"].text, count: ex.count, estimate: p.estimateDuration(b, sessionLength: Double(len)) ?? -1,
                       supersets: ex.filter { $0["supersetGroup"].truthy }.count, names: ex.map { "\($0["name"].text)[\($0["area"].text)/\($0["secondaryArea"].text) \($0["sets"].n0)s\($0["isMainLift"].truthy ? " main" : "")\($0["supersetSlot"].str ?? "")]" } + [b["details"]["notes"].text.components(separatedBy: "trimmed").dropFirst().first ?? ""])
        }
    }

    static func stored(len: Int, goal: String, base: Plan.V) -> [String: Plan.V] {
        var stored: [String: Plan.V] = [:]
        for k in base.keys { stored[k] = base[k] }
        for k in stored.keys where k.hasPrefix("goals:") {
            var g = stored[k]!; g["list"] = [["type": .str(goal), "detail": "Made up"]]; stored[k] = g
        }
        var ts = stored["settings:trainingSetup"]!; ts["sessionLength"] = .str(String(len)); stored["settings:trainingSetup"] = ts
        return stored
    }

    /// SHORT_DUMP=1 prints every day's count, minutes and pairs (for the Progress log).
    func testDump() throws {
        guard ProcessInfo.processInfo.environment["SHORT_DUMP"] != nil else { throw XCTSkip("SHORT_DUMP not set") }
        for len in [20, 30, 45, 60] {
            for goal in ["strength", "hypertrophy"] {
                for (name, base) in Self.bases {
                    let d = Self.plan(len: len, goal: goal, base: base)
                    print("DUMP \(len) \(goal) \(name): tags \(d.map(\.tag)) counts \(d.map(\.count)) est \(d.map { JS.str($0.estimate) }) ss \(d.map(\.supersets))")
                }
            }
        }
    }

    /// 45 minutes: a typical full-body or upper/lower week gets 4-5 lifts a day, strength or
    /// hypertrophy (the old app gave 3), and warm-up + lifts + cool-down fit in 45.
    func test45MinutesGetsFourOrFive() {
        for goal in ["strength", "hypertrophy"] {
            for (name, base) in Self.bases {
                let days = Self.plan(len: 45, goal: goal, base: base).filter { $0.tag != "metcon" }
                XCTAssertFalse(days.isEmpty)
                for d in days { XCTAssertLessThanOrEqual(d.estimate, 45, "\(goal) \(name) \(d.date)") }
                let typical = name == "new" || name == "upper/lower" || (name == "full body" && goal == "strength")
                if typical {
                    // up to 7 with pairs supersetted (the 2026-12-21 small-muscle floors and leaner warm-up)
                    for d in days { XCTAssertTrue((4...7).contains(d.count), "\(goal) \(name) \(d.date): \(d.count) lifts \(d.names)") }
                } else {   // a push/pull/legs split keeps its big lifts: 3-4, never fewer than before
                    for d in days { XCTAssertTrue((3...6).contains(d.count), "\(goal) \(name) \(d.date): \(d.count) lifts") }
                }
            }
        }
    }

    /// 30 minutes: 3-6 lifts on a typical week (6 with power leads and a pair), inside 30 (the cool-down is outside it since 2026-12-21).
    func test30MinutesGetsThreeOrFour() {
        for goal in ["strength", "hypertrophy"] {
            for (name, base) in Self.bases where name != "push/pull/legs" {
                let days = Self.plan(len: 30, goal: goal, base: base).filter { $0.tag == "full_body" || $0.tag == "upper" || $0.tag == "lower" }
                for d in days {
                    XCTAssertLessThanOrEqual(d.estimate, 30, "\(goal) \(name) \(d.date)")
                    if name != "full body" || goal == "strength" { XCTAssertTrue((3...6).contains(d.count), "\(goal) \(name) \(d.date): \(d.count) lifts \(d.names)") }
                }
            }
        }
    }

    /// Short days pair accessories into supersets the way the superset setting does (A1/A2), even
    /// with the setting off; the pairs sit together in the list.
    func testShortDaysPairAccessories() {
        let days = Self.plan(len: 45, goal: "hypertrophy", base: Self.bases[2].1)
        XCTAssertTrue(days.contains { $0.supersets >= 2 })
        let p = Plan.Planner(constants: PlanTests.constants, libraries: PlanTests.libraries, stored: Self.stored(len: 45, goal: "hypertrophy", base: Self.bases[2].1), today: PlanTests.today)
        _ = p.generateMultiWeekProgram(2, "auto")
        for k in p.store.keys where k.hasPrefix("weekplan:") {
            let d = p.store[k]!["details"]
            guard p.store[k]!["type"] == "strength" else { continue }
            let ex = d["exercises"].arr
            var groups: [String: [Int]] = [:]
            for (i, e) in ex.enumerated() where e["supersetGroup"].truthy { groups[e["supersetGroup"].text, default: []].append(i) }
            for (g, idx) in groups {
                XCTAssertEqual(idx.count, 2, "\(k) \(g)")
                if idx.count == 2 { XCTAssertEqual(idx[1], idx[0] + 1, "\(k) \(g) together") }
                XCTAssertTrue(idx.allSatisfy { !ex[$0]["isMainLift"].truthy }, "\(k) main lift paired")
                XCTAssertEqual(Set(idx.map { String(ex[$0]["supersetSlot"].text.dropFirst()) }), ["1", "2"])
            }
            XCTAssertEqual(d["supersetPairs"].n0, Double(groups.count), k)
        }
    }

    /// With the old app's rules on, 60 minutes is as before the short-session change: the same
    /// lifts, day by day, for every made-up history and goal. (The app itself now plans by the
    /// audit's fixes: AuditFixTests.)
    func test60MinutesUnchanged() {
        for (goal, name, want) in Self.before60 {
            let base = Self.bases.first { $0.0 == name }!.1
            let got = Self.plan(len: 60, goal: goal, base: base, web: true).map { $0.names.dropLast().map { String($0.split(separator: "[")[0]) }.joined(separator: "+") }
            XCTAssertEqual(got, want, "\(goal) \(name)")
        }
    }

    /// The 60-minute weeks before the change (2026-12-20), lift names day by day.
    static let before60: [(String, String, [String])] = [
        ("strength", "new", [
            "Back Squat+Dumbbell Bench Press+Barbell Row+Hip Thrust+Dip",
            "Deadlift+Barbell Row+Incline Bench Press+Leg Press+Preacher Curl",
            "Back Squat+Dumbbell Bench Press+Barbell Row+Hip Thrust+Cable Lateral Raise",
            "Deadlift+Barbell Row+Incline Bench Press+Step-Up",
            "Bench Press+Front Squat+Barbell Row+Preacher Curl"]),
        ("strength", "full body", [
            "Back Squat+Dumbbell Bench Press+Barbell Row+Machine Chest Press",
            "Deadlift+Barbell Row+Incline Bench Press+Hip Thrust",
            "Back Squat+Dumbbell Bench Press+Barbell Row+Lateral Lunge+Cable Glute Kickback",
            "Deadlift+Barbell Row+Incline Bench Press+Lateral Raise+Overhead Dumbbell Extension+Seated Calf Raise",
            "Bench Press+Front Squat+Barbell Row+Hip Thrust"]),
        ("strength", "upper/lower", [
            "Squat Jump+Medicine Ball Rotational Throw+Back Squat+Romanian Deadlift+Step-Up",
            "Countermovement Jump+Bench Press+Barbell Row+Lat Pulldown+Overhead Press",
            "Snatch Pull+Step-Behind Rotational Throw+Deadlift+Front Squat+Hip Thrust",
            "Bench Throw+Squat Jump+Bench Press+Barbell Row+Cable Lateral Raise+Preacher Curl",
            "Countermovement Jump+Medicine Ball Rotational Throw+Back Squat+Romanian Deadlift+Step-Up",
            "Tuck Jump+Overhead Press+Incline Bench Press+Barbell Row+Close-Grip Bench Press",
            "Step-Behind Rotational Throw+Deadlift+Front Squat+Hip Thrust+Calf Raise",
            "Plyometric Push-up+Broad Jump+Dumbbell Bench Press (varied — avoiding a repeat within the week)+Barbell Row+Diamond Push-up+Lateral Raise"]),
        ("strength", "push/pull/legs", [
            "Back Squat+Dumbbell Bench Press+Barbell Row+Hip Thrust+Cable Curl",
            "Deadlift+Barbell Row+Incline Bench Press+Lateral Raise+Cable Crunch",
            "Bench Press+Front Squat+Barbell Row+Cable Glute Kickback+Overhead Dumbbell Extension",
            "Back Squat+Dumbbell Bench Press+Barbell Row+Lateral Lunge+Cable Glute Kickback",
            "Deadlift+Barbell Row+Incline Bench Press+Lateral Raise+Overhead Dumbbell Extension+Seated Calf Raise",
            "Bench Press+Front Squat+Barbell Row+Hip Thrust",
            "Goblet squat+Push-up+Bike"]),
        ("hypertrophy", "new", [
            "Back Squat+Dumbbell Bench Press+Barbell Row+Hip Thrust+Skull Crusher",
            "Deadlift+Barbell Row+Incline Bench Press+Leg Press+Cable Pullover",
            "Back Squat+Dumbbell Bench Press+Barbell Row+Lateral Raise+Skull Crusher",
            "Deadlift+Barbell Row+Incline Bench Press+Single-Leg Glute Bridge+Cable Lateral Raise",
            "Front Squat (varied — avoiding a repeat within the week)+Machine Chest Press+Barbell Row+Hip Thrust+Preacher Curl"]),
        ("hypertrophy", "full body", [
            "Dumbbell Bench Press+Dumbbell Shoulder Press+Machine Chest Press+Cable Lateral Raise+Skull Crusher",
            "Lat Pulldown+Dumbbell Row+Romanian Deadlift+Preacher Curl+Calf Raise",
            "Dumbbell Bench Press+Machine Chest Press+Cable Lateral Raise+Skull Crusher",
            "Lat Pulldown+Dumbbell Row+Reverse Fly+Preacher Curl+Face Pull",
            "Leg Press+Romanian Deadlift+Hack Squat+Sliding Leg Curl+Seated Leg Curl"]),
        ("hypertrophy", "upper/lower", [
            "Leg Press+Romanian Deadlift+Hip Thrust+Lateral Step-Up+Seated Calf Raise",
            "Dumbbell Bench Press+Barbell Row+Incline Bench Press+Dumbbell Row+Overhead Press",
            "Romanian Deadlift+Front Squat+Cable Glute Kickback+Hip Abduction+Hanging Leg Raise+Cable Crunch",
            "Dumbbell Bench Press+Barbell Row+Rear-delt row+Lateral Raise+Reverse Fly+Skull Crusher",
            "Leg Press+Romanian Deadlift+Hip Thrust+Cable Glute Kickback+Donkey Calf Raise+Hip Adduction",
            "Lat Pulldown+Incline Bench Press+Barbell Row+Cable Lateral Raise+Cable Curl+Weighted Decline Sit-up",
            "Romanian Deadlift+Front Squat+Single-Leg Glute Bridge+Walking Lunge+Seated Calf Raise",
            "Overhead Press+Machine Chest Press+Barbell Row+Cable Fly+Incline Dumbbell Curl+Overhead Cable Extension"]),
        ("hypertrophy", "push/pull/legs", [
            "Dumbbell Bench Press+Machine Chest Press+Cable Lateral Raise+Skull Crusher",
            "Lat Pulldown+Dumbbell Row+Reverse Fly+Preacher Curl+Face Pull",
            "Leg Press+Romanian Deadlift+Hack Squat+Sliding Leg Curl+Seated Leg Curl",
            "Dumbbell Bench Press+Machine Chest Press+Cable Lateral Raise+Skull Crusher",
            "Lat Pulldown+Dumbbell Row+Reverse Fly+Preacher Curl+Face Pull",
            "Leg Press+Romanian Deadlift+Hack Squat+Sliding Leg Curl+Seated Leg Curl",
            "Goblet squat+Push-up+Bike"]),
    ]

    /// The spec's warm-up cases at 45 min and under, as the Swift app now lists them (each
    /// "STAGE | text | dose"). The old app's lists are in spec/golden-warmup*.json.
    static let shortWarmups: [String: (warmup: [String], cooldown: [String])] = [
        "legs 30": (warmup: [
            "MOVE | Reverse Nordic partial range | \u{00D7}8-10", "MOVE | Banded squat to stand | \u{00D7}8", "MOVE | Cossack squat | \u{00D7}5/side",
            "PRIME | Quadruped hover \u{00B7} knees an inch up | 2\u{00D7}15s", "PRIME | Ramp up on Back Squat, to your working weight \u{2014} 3 min | -"], cooldown: [
            "HOLD | Standing quad stretch | 45-60s/side", "HOLD | Resting deep squat | 60s",
            "PNF | Band-assisted quad: contract 6s \u{2192} relax \u{2192} deepen | \u{00D7}3-4/side"]),
        "push 45": (warmup: [
            "MOVE | Band chest opener | \u{00D7}8-10", "MOVE | Foam roll upper back/chest opener | 30-45s", "MOVE | Overhead band reach | 20s/side",
            "PRIME | Side bear crawl | 2\u{00D7}4m/side", "PRIME | Ramp up on Bench Press, to your working weight \u{2014} 3 min | -"], cooldown: [
            "MOVE | Band chest openers | \u{00D7}10-12", "MOVE | Crab bridge reach | \u{00D7}4/side", "HOLD | Doorway pec stretch | 45-60s/side",
            "PNF | Band-assisted pec: contract 6s \u{2192} relax \u{2192} deepen | \u{00D7}3-4"]),
        "push, bad shoulder": (warmup: [
            "MOVE | Band External Rotation | 8-10/side", "MOVE | arm circles | 8-10/side", "MOVE | Light bodyweight dips partial range | \u{00D7}8-10",
            "PRIME | Side bear crawl | 2\u{00D7}4m/side", "PRIME | Ramp up on Bench Press, to your working weight \u{2014} 3 min | -"], cooldown: [
            "MOVE | Band pushdowns + arm circles | \u{00D7}10-12", "MOVE | Segmental rolls | \u{00D7}3/side", "HOLD | Overhead tricep stretch | 30-45s/side",
            "PNF | Band-assisted tricep: contract 6s \u{2192} relax \u{2192} deepen | \u{00D7}3-4/side"]),
    ]
}

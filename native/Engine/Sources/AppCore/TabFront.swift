import Foundation
import Engine
import StoreCore

/* THE FIRST SCREEN OF FUEL, RECOVER, PLAN AND PROGRESS: a headline in two rows, a line, one picture, a few
   numbers each with a word for how it is going, and one thing to do. The words here, the drawing in the app's
   TabFront.swift. Train's own is FrontPage. */
public struct TabFront: Equatable {
    public struct Number: Equatable {
        public var key: String, figure: String, label: String, spoken: String
        public var standing: Standing? = nil
    }
    public struct Action: Equatable {
        /// "Tonight" over "Bed by 22:35"; what VoiceOver says for the two.
        public var kicker: String, title: String, spoken: String
        /// The button beside it, and what it is called in full.
        public var button: String? = nil, buttonSpoken: String? = nil
    }
    public var title: String
    public var line: String
    public var numbers: [Number]
    public var action: Action
    public var headline: [String] { title.components(separatedBy: "\n") }
}

/// A run of values as a line: nil where a day has none.
public struct FrontLine: Equatable {
    public var values: [Double?], from: String, to: String, spoken: String
    /// What is good or usual, behind the line.
    public var band: ChartBand? = nil
    /// The least the line's height stands for, so a small wobble does not look like a cliff.
    public var span: Double = 1

    /// Each value across and up the picture, 0 to 1; empty with fewer than two.
    public var points: [(x: Double, y: Double)] {
        guard values.compactMap({ $0 }).count > 1 else { return [] }
        let r = range
        return values.enumerated().compactMap { i, x in x.map { (Double(i) / Double(values.count - 1), ($0 - r.lo) / (r.hi - r.lo)) } }
    }
    /// The band's foot and top the same way up; the top is 1 or more when it goes on past the picture.
    public var bandAt: (lo: Double, hi: Double)? {
        guard let band else { return nil }
        let r = range
        return ((band.lo - r.lo) / (r.hi - r.lo), band.hi.map { ($0 - r.lo) / (r.hi - r.lo) } ?? .infinity)
    }
    private var range: (lo: Double, hi: Double) { ChartBand.range(values.compactMap { $0 }, band: band, span: span) }
}

// MARK: Fuel

extension FuelScreen {
    /// "Lunch", by the clock.
    static func mealNow(_ hour: Double) -> String { hour < 10.5 ? "Breakfast" : hour < 15 ? "Lunch" : hour < 17.5 ? "Snack" : "Dinner" }

    /// Protein, carbs or water against the pace by this hour; nil before there is a pace to go by.
    func standing(_ key: String) -> Standing? {
        guard !scores.early else { return nil }
        switch key {
        case "water": return Standing.target(scores.hydration, good: "On track", fair: "A bit behind", poor: "Low")
        case "carbs":
            guard eff.hasCarbs, targets.carbs > 0 else { return nil }
            return .food(min(100, 100 * carbsGrams / (targets.carbs * max(scores.frac, 0.05)) / 0.95))
        default: return .food(scores.protScore)
        }
    }

    public var front: TabFront {
        let more = JS.round(targets.cal) - JS.round(caloriesEaten), say = status(hydration: false).p
        let units = ["protein": " g", "carbs": " g", "water": " L"]
        let aims = ["protein": groupedNumber(targets.protein), "carbs": groupedNumber(targets.carbs), "water": toFixed(targets.water / 1000, 1)]
        let meal = Self.mealNow(scores.hour)
        return TabFront(title: "\(groupedNumber(abs(more)))\n\(more < 0 ? "calories over" : "calories left")",
                        // Your own target under the safe floor: the warning, in place of how the day is going.
                        line: floorNote ?? (caloriesEaten == 0 && eff.water == 0 ? "Log a meal or some water." : say.isEmpty || scores.early || firstDay ? "\(calories) of \(groupedNumber(targets.cal)) eaten." : say),
                        numbers: cards.map { c in
                            TabFront.Number(key: c.key, figure: c.figure + (c.figure == "\u{2013}" ? "" : units[c.key] ?? ""), label: "of \(aims[c.key] ?? "") \(c.label.lowercased())",
                                            spoken: c.spoken, standing: standing(c.key))
                        },
                        action: .init(kicker: meal, title: "What did you eat?", spoken: "\(meal). What did you eat?", button: "Log", buttonSpoken: "Log meal"))
    }
}

// MARK: Recover

extension RecoverScreen {
    /// `bed`: tonight's bedtime as it is set on its rail; `set`: the reminder already on for tonight.
    public func front(health: Bool, bed: String?, set: String?) -> TabFront {
        let c = charge, h = hero(.charge, health: health)
        var title = "Nothing\nin yet"
        if readings.sessionDone { title = "Session\ndone" }
        else if c != nil, readings.early { title = "Learning\nyour normal" }
        else if let s = Band.say("charge", c) { title = FrontPage.rows(s.t) }

        let sleepWord = Standing.sleep(score: pillars.sleep, hours: last, need: plan.need)
        let none = noNight(health: health)
        let n: [TabFront.Number] = [
            .init(key: "charge", figure: c.map(JS.str) ?? "\u{2013}", label: "Charge", spoken: c.map { "Charge \(JS.str($0)) out of 100" } ?? "Charge, not known yet", standing: .charge(c, early: readings.early)),
            // The score, and the hours it is for; the hours alone until there is a score.
            .init(key: "sleep", figure: last > 0 ? pillars.sleep.map(JS.str) ?? hm(last) : "\u{2013}", label: last > 0 && pillars.sleep != nil ? "sleep, \(hm(last))" : "asleep",
                  spoken: sleepCard?.spoken ?? "Sleep, " + none.lowercased(), standing: sleepWord),
            .init(key: "heart", figure: rhr.map(JS.str) ?? "\u{2013}", label: "resting", spoken: rhr.map { "Resting heart rate \(JS.str($0))" } ?? "Resting heart rate, not known yet",
                  standing: .heart(records: records, today: day.today, now: rhr))]

        // Nothing in for today: the way to put it in comes before tonight.
        let action: TabFront.Action
        if c == nil || last == 0, h.button != "See why" || last == 0 {
            action = .init(kicker: "Last night", title: none == "Not logged" ? "Not logged" : "Not in yet", spoken: "Last night, " + none.lowercased(), button: h.button == "Connect" ? "Connect" : "Check in")
        } else if let bed {
            let on = set == bed
            action = .init(kicker: "Tonight", title: "Bed by \(bed)", spoken: "Tonight, bed by \(bed)",
                           button: SampleData.isOn(records) ? nil : on ? "Set" : "Remind me", buttonSpoken: on ? "Set for \(bed)" : "Remind me")
        } else {
            action = .init(kicker: "Tonight", title: "No bedtime yet", spoken: "Tonight, no bedtime yet")
        }
        return TabFront(title: title, line: insight(.charge, health: health), numbers: n, action: action)
    }

    /// Charge over the last seven days: the mornings gone, and today as it is now.
    public var frontLine: FrontLine {
        let days = (0..<7).reversed().map { Day.shift(day.today, -$0) }
        let v = days.map { $0 == day.today ? charge ?? readings.chargeOn($0) : readings.chargeOn($0) }
        let first = ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"][Day.weekdayMon0(days[0])]
        let said = zip(days, v).compactMap { d, x in x.map { "\(Self.dayLetter(d)) \(JS.str(JS.round($0)))" } }.joined(separator: ", ")
        return FrontLine(values: v, from: "Last " + first, to: "Today", spoken: said.isEmpty ? "Charge, nothing yet" : "Charge, the last seven days. \(said).",
                         band: readings.early ? nil : .charge, span: 20)
    }
}

// MARK: Plan

extension PlanTiles {
    /// The first screen of Plan. `week`: this week's sessions; `race`: a dated one ahead; `ask`: one just run.
    public static func front(screen s: BuildScreen, tiles t: PlanTiles, block p: BlockPage, week: TrainWeek, race: RaceCountdown?, ask: RaceAsk?) -> TabFront {
        let n: [TabFront.Number] = smalls(board: s.board, tiles: t).map { c in
            let g = s.board.goals.first
            let how: Standing? = c.key == "goal" ? g.flatMap { $0.reached || $0.finish != nil ? Standing(.good, "Reached") : $0.standing } : nil
            // "Reached" is the word under it: the label stays the goal's own.
            let label = c.key == "goal" && c.of == "Reached" ? g.flatMap { goalParts($0.title).of } ?? "goal" : c.of
            if c.key == "weight", c.figure == "\u{2014}" { return TabFront.Number(key: c.key, figure: "Add", label: "a weigh-in", spoken: c.spoken) }
            return TabFront.Number(key: c.key, figure: c.figure, label: label, spoken: c.spoken, standing: how)
        }
        let planned = week.sessionsPlanned
        var a = TabFront.Action(kicker: "This week", title: planned == 0 ? "Not planned" : "\(planned) session\(planned == 1 ? "" : "s")",
                                spoken: planned == 0 ? "This week, not planned" : "This week, \(planned) session\(planned == 1 ? "" : "s")", button: "Plan", buttonSpoken: "Plan my week")
        let next = p.ring.next.map { "Next: \($0.title), \($0.day == "Today" || $0.day == "Tomorrow" ? $0.day.lowercased() : $0.day)." }
        if let ask {
            a = .init(kicker: ask.label, title: "Not this time?", spoken: "\(ask.label). Not this time?", button: "Did not race")
            return TabFront(title: "How did\nit go?", line: "One line sets up what comes next.", numbers: n, action: a)
        }
        if let r = race {
            return TabFront(title: r.days == 0 ? "Race\nday" : "\(r.figure) \(r.beside ?? "days")\nto race day", line: "\(r.name). \(r.line)", numbers: n, action: a)
        }
        guard let b = s.block else {
            return TabFront(title: "No plan\nyet", line: s.board.goals.isEmpty ? "Set a goal and Plan builds the weeks." : "Plan the week and it starts.", numbers: n, action: a)
        }
        return TabFront(title: "Week \(b.week)\nof \(b.length)", line: next ?? "The sessions show once the week is planned.", numbers: n, action: a)
    }
}

extension BlockPage {
    /// How the block's tiles sit in `width` by `height`: how many across in a week, and how big, the way
    /// that leaves them largest.
    public static func grid(weeks: Int, most: Int, width: Double, height: Double, gap: Double = 4, between: Double = 12, largest: Double = 54) -> (across: Int, side: Double) {
        let n = Double(max(1, weeks)), col = (width - between * (n - 1)) / n
        var best = (across: 1, side: 0.0)
        for a in 1...3 {
            let rows = Double((max(1, most) + a - 1) / a)
            let side = min(largest, (col - gap * Double(a - 1)) / Double(a), (height - gap * (rows - 1)) / rows)
            if side > best.side + 0.5 { best = (a, side) }
        }
        return best
    }
}

// MARK: Progress

extension TrackScreen {
    public func front(_ pick: Metric, week: TrainWeek, muscles: MusclesScreen, records: RecordBag) -> TabFront {
        let action = Self.muscleAction(muscles)
        let weekNumber = TabFront.Number(key: "week", figure: "\(week.workouts) of \(week.sessionsPlanned)", label: "sessions", spoken: "\(week.workouts) of \(week.sessionsPlanned) sessions this week", standing: .sessions(week))
        guard !isEmpty else {
            // No body readings yet: this week leads.
            if week.sessionsPlanned > 0 {
                return TabFront(title: "\(week.workouts) of \(week.sessionsPlanned)\nsessions", line: "This week. Your charts start as you weigh in and sleep.", numbers: [], action: action)
            }
            return performance.isEmpty
                ? TabFront(title: "Nothing\nto show yet", line: Sections.trendsWait(records), numbers: [], action: action)
                : TabFront(title: "Your\ntraining", line: "What you have logged so far is below.", numbers: [], action: action)
        }
        let k = shown(pick), m = Self.meta(k, units: units), hours = k == .sleepHrs || k == .sleepDebt
        let all = dated[k] ?? [], month = all.filter { $0.date > Day.shift(today, -28) && $0.date <= today }.map(\.v)
        let avg = Self.averaged.contains(k)
        func text(_ v: Double) -> String { hours ? Self.hoursText(v, clock: true) : k == .charge ? JS.str(JS.round(v)) : Self.one(v) }
        let unit = k == .weight ? " " + m.unit : k == .bodyFat ? "%" : ""

        // The headline: which way it went against the 28 days before, or where it stands.
        var title = "\(m.name)\n", line = "The last 28 days against the 28 before."
        if k == .sleepDebt, let v = all.last?.v {
            title += "is " + text(v); line = hero(k).caption
        } else if let d = Self.change(all, days: 28, today: today, least: avg ? month.count + 7 : 2) {
            let step = k == .charge ? JS.round(abs(d)) : hours ? JS.round(abs(d) * 60) / 60 : JS.round(abs(d) * 10) / 10
            title += step < (hours ? 1 / 60 : 0.1) ? "is steady" : "is \(d > 0 ? "up" : "down") " + (hours ? Self.hoursText(step) : k == .charge ? JS.str(step) : Self.one(step) + unit)
        } else if avg, let v = Self.mean(month) {
            title += "averages " + text(v); line = hero(k).caption
        } else if let v = all.last?.v {
            title += "is " + text(v) + unit; line = "A few more readings and it says which way it is going."
        }

        let need = Pillars.sleepNeed(records)
        func stands(_ v: Double) -> Standing? {
            switch k {
            case .charge: return .charge(v)
            case .sleepHrs: return .sleep(score: min(100, max(0, 100 * (v - 4) / (need - 4))), hours: v, need: need)
            case .restingHR: return .heart(records: records, today: today, now: v)
            default: return nil
            }
        }
        var n: [TabFront.Number] = []
        if let l = all.last {
            let now = l.date == today, when = k == .sleepHrs && now ? "last night" : now ? "today" : TrackFmt.trackDate(l.date)
            n.append(.init(key: "latest", figure: text(l.v), label: unit.isEmpty ? when : "\(m.unit), \(when)", spoken: "\(m.name), \(text(l.v))\(unit), \(when)", standing: stands(l.v)))
        }
        if k != .sleepDebt, let v = Self.mean(month) { n.append(.init(key: "average", figure: text(v), label: "average", spoken: "28-day average, \(text(v))\(unit)", standing: stands(v))) }
        if week.sessionsPlanned > 0 { n.append(weekNumber) }
        return TabFront(title: title, line: line, numbers: n, action: action)
    }

    /// The measure's last 28 readings.
    public func frontLine(_ pick: Metric, spoken: String, records: RecordBag, early: Bool) -> FrontLine {
        let h = hero(pick), k = shown(pick)
        let span: [Metric: Double] = [.charge: 20, .restingHR: 6, .sleepHrs: 2, .sleepDebt: 2, .weight: 1.5, .bodyFat: 1.5]
        return FrontLine(values: h.bars.map { $0 }, from: h.from, to: h.to, spoken: spoken, band: .of(k, records: records, today: today, early: early), span: span[k] ?? 1)
    }

    /// The muscle furthest under its week's sets.
    public static func muscleAction(_ m: MusclesScreen) -> TabFront.Action {
        let aimed = m.rows.contains { $0.aim != nil && $0.lifted }, title: String
        if m.easyWeek, aimed { title = "Easy week" }
        else if let (worst, n) = m.shortest { title = "\(worst.name) needs \(JS.str(n)) set\(n == 1 ? "" : "s")" }
        else { title = aimed ? "None short on sets" : "No sets yet" }
        return .init(kicker: "Muscles", title: title, spoken: "Muscles, " + title)
    }
}

extension MusclesScreen {
    public var front: (title: String, line: String) {
        let aimed = rows.filter { $0.aim != nil && $0.lifted }
        let good = aimed.filter { $0.word == "sets" }.count, low = aimed.filter { $0.word.hasSuffix("low") }.map(\.name)
        if aimed.isEmpty { return ("No sets\nyet", "Fills in as you log lifts.") }
        if easyWeek { return ("Easy\nweek", "Fewer sets on purpose.") }
        return ("\(good) of \(aimed.count)\non target", low.isEmpty ? "None short on sets." : "Low: " + low.prefix(3).joined(separator: ", ") + (low.count > 3 ? " and \(low.count - 3) more." : "."))
    }
}

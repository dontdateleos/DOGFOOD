import Foundation
import Engine
import StoreCore

/* NOT FEELING 100%. Unwell and Away turn the next days into rest; Run down keeps them and makes them easy.
   After being unwell the first days back are easy too: half the sets at the same weights, runs easy and
   shorter. A race stays where it is. What each day held is kept (settings:ease), so "I'm better" puts the
   rest of it back at any time: a few easy days first when you were unwell. */
public enum EaseOff {
    public enum Reason: String, CaseIterable {
        case unwell, rundown, hurts, away
        public var label: String {
            switch self {
            case .unwell: return "Unwell"
            case .rundown: return "Run down"
            case .hurts: return "Something hurts"
            case .away: return "Away"
            }
        }
    }
    public static let key = "settings:ease"
    public static let lengths: [(days: Int, label: String)] = [(2, "2 days"), (4, "4 days"), (7, "A week")]
    /// On a session made easy, so nothing else trims it or adds to it that day.
    public static let mark = "eased"
    static let runShare = 0.6

    /// How many easy days follow days off unwell: about half as many, and one more.
    static func easyDays(after off: Int) -> Int { (off + 1) / 2 + 1 }

    // MARK: starting

    public struct Plan {
        public var writes: [RecordWrite]
        /// What changes, a line each.
        public var lines: [String]
        public var toast: String
        public var outcome: ProgramMore.Outcome
    }

    public static func plan(_ why: Reason, days: Int, day: AppDay, records: RecordBag, content: EngineContent) -> Plan {
        let t = day.today
        if why == .hurts {
            return Plan(writes: [], lines: ["Say where it hurts and how bad it is.", "Your sessions change to work around it."], toast: "",
                        outcome: .init(writes: [], undo: [], message: "", isError: true))
        }
        let back = Day.shift(t, days)
        var m = Maker(records: records, day: day, content: content)
        var lines: [String] = [], full = back
        let open = PlanKeep.openDates((0..<days).map { Day.shift(t, $0) }, today: t, records: records)
        if why == .rundown {
            open.forEach { m.ease($0) }
            lines = [m.eased.isEmpty ? "\(span(open, today: t)): take it easy. Nothing hard is planned." : "\(span(open, today: t)): half the sets, and shorter, easy runs.",
                     "Full sessions again from \(name(back, today: t))."]
        } else {
            var races: [String] = []
            for d in open { if m.hasRace(d) { races.append(d) } else { m.rest(d, why) } }
            if !open.isEmpty { lines.append("\(span(open, today: t)) \(open.count == 1 ? "becomes" : "become") rest.") }
            if let r = races.first { lines.append("Your race \(Day.between(t, r) < 2 ? "" : "on ")\(name(r, today: t)) stays.") }
            if why == .unwell {
                full = Day.shift(back, easyDays(after: days))
                m.ease(from: back, to: full)
                lines.append(m.eased.first.map { "\(name($0, today: t)) starts back easy." } ?? "Start back with something easy.")
                lines.append("Full sessions again from \(name(full, today: t)).")
            } else { lines.append("The plan carries on from \(name(back, today: t)).") }
        }
        let w = m.done(why, from: t, back: back, full: full)
        let toast = why == .rundown ? "Easy until \(name(back, today: t))" : "Resting until \(name(back, today: t))"
        return Plan(writes: w, lines: lines, toast: toast, outcome: .init(writes: w, undo: w.map { ($0.key, records[$0.key]) }, message: toast, isError: false))
    }

    // MARK: while it lasts

    public struct Spell: Equatable {
        public var reason: Reason
        /// The first day, the first day training is back, and the first full one.
        public var from: String, back: String, full: String
        public var kicker: String, headline: String, button: String
        /// The button that keeps it going two days more.
        public var more: String
        public var resting: Bool
    }
    /// The one running today.
    public static func spell(day: AppDay, records: RecordBag) -> Spell? {
        let t = day.today
        guard let o = records.object(key), let why = Reason(rawValue: o.string("reason") ?? ""),
              let from = o.string("from"), let back = o.string("back"), let full = o.string("full"), from <= t, t < full else { return nil }
        let resting = t < back
        let headline = !resting ? "Easing back until \(name(full, today: t))" : why == .rundown ? "Easy until \(name(back, today: t))"
            : why == .away ? "Away until \(name(back, today: t))" : "Resting until \(name(back, today: t))"
        return Spell(reason: why, from: from, back: back, full: full, kicker: !resting ? "After being unwell" : why.label, headline: headline,
                     button: !resting ? "Full sessions now" : why == .away ? "I\u{2019}m back" : "I\u{2019}m better",
                     more: resting ? "2 more days" : "Unwell again", resting: resting && why != .rundown)
    }

    /// Better before it was over: what is left goes back as it was planned. After days off unwell the next few stay easy.
    public static func better(day: AppDay, records: RecordBag, content: EngineContent) -> ProgramMore.Outcome? {
        // A no-gym spell laid over this one comes off first and goes back on after.
        if spell(day: day, records: records) != nil, let r = Layers.under(key, over: NoGym.key, day: day, records: records, content: content, { better(day: day, records: $0, content: content) }) { return r }
        let t = day.today
        guard let s = spell(day: day, records: records), let o = records.object(key) else { return nil }
        var m = Maker(records: records, day: day, content: content)
        let changed = m.restore(o, from: t)
        let off = Day.between(s.from, t)
        var message = o.bool(replannedMark) == true ? "Back. Your days off are free to plan again"
            : changed ? "Back to the plan. Sessions you changed stay as they are" : "Back to the plan"
        var w: [RecordWrite]
        if s.reason == .unwell, t < s.back, off > 0 {
            let full = Day.shift(t, easyDays(after: off))
            m.forget()
            m.ease(from: t, to: full)
            w = m.done(.unwell, from: s.from, back: t, full: full)
            message = "Back, and easy until \(name(full, today: t))"
        } else { w = m.finished() }
        w = last(w)
        return .init(writes: w, undo: w.map { ($0.key, records[$0.key]) }, message: message, isError: false)
    }
    /// One write a key, the last.
    static func last(_ w: [RecordWrite]) -> [RecordWrite] {
        var seen = Set<String>()
        return w.reversed().filter { seen.insert($0.key).inserted }.reversed()
    }

    /// Not over yet: two days more of the same, or two days off again once you were easing back.
    public static func longer(day: AppDay, records: RecordBag, content: EngineContent) -> ProgramMore.Outcome? {
        if spell(day: day, records: records) != nil, let r = Layers.under(key, over: NoGym.key, day: day, records: records, content: content, { longer(day: day, records: $0, content: content) }) { return r }
        let t = day.today
        guard let s = spell(day: day, records: records), let o = records.object(key) else { return nil }
        var m = Maker(records: records, day: day, content: content)
        // From the sessions as they were planned, so a day already made easy is not halved again.
        _ = m.restore(o, from: t)
        m.forget()
        let back = Day.shift(max(t, s.back), 2)
        var full = back
        let open = m.open(from: t, to: back)
        if s.reason == .rundown { open.forEach { m.ease($0) } }
        else {
            for d in open where !m.hasRace(d) { m.rest(d, s.reason) }
            if s.reason == .unwell { full = Day.shift(back, easyDays(after: Day.between(s.from, back))); m.ease(from: back, to: full) }
        }
        let w = last(m.done(s.reason, from: s.from, back: back, full: full, replanned: o.bool(replannedMark) == true))
        let say = s.reason == .rundown ? "Easy until \(name(back, today: t))" : s.reason == .away ? "Away until \(name(back, today: t))" : "Resting until \(name(back, today: t))"
        return .init(writes: w, undo: w.map { ($0.key, records[$0.key]) }, message: say, isError: false)
    }

    /// The days ahead were planned again (a replan, Clear plan, a coach's plan): the sessions rest took off
    /// belong to the old plan and never come back over the new one. The days off themselves still end.
    static let replannedMark = "replanned"
    public static func replanned(_ records: RecordBag) -> RecordWrite? {
        guard var o = records.object(key), let before = o.objects("before") else { return nil }
        func gone(_ v: JSONValue?) -> Bool { v == nil || v == .null }
        let left = before.filter { !(($0.string("key") ?? "").hasPrefix("weekplan:") && gone($0["now"])) }
        guard left.count < before.count else { return nil }
        o["before"] = .array(left.map { .object($0) }); o.setBool(replannedMark, true)
        return (key: key, value: .object(o))
    }

    /// The same spell laid again over the days as they are now in `records`.
    static func again(_ o: JSONObject, day: AppDay, records: RecordBag, content: EngineContent) -> [RecordWrite] {
        guard let why = Reason(rawValue: o.string("reason") ?? ""), let from = o.string("from"), let back = o.string("back"), let full = o.string("full") else { return [] }
        var m = Maker(records: records, day: day, content: content)
        let t = day.today
        if why == .rundown { m.ease(from: t, to: back) }
        else {
            for d in m.open(from: t, to: back) where !m.hasRace(d) { m.rest(d, why) }
            if why == .unwell { m.ease(from: max(t, back), to: full) }
        }
        return last(m.done(why, from: from, back: back, full: full, replanned: o.bool(replannedMark) == true))
    }

    // MARK: words

    /// "Today", "Sunday", or "Wed 24 Jun" from a week off.
    static func name(_ d: String, today: String) -> String {
        let n = Day.between(today, d)
        return n == 0 ? "today" : n == 1 ? "tomorrow" : n < 7 ? TrainMore.dayFull[Day.weekdayMon0(d)] : ProgramMore.dateWords(d, today: today)
    }
    /// "Wed to Sat", "Today" for one.
    static func span(_ dates: [String], today: String) -> String {
        guard let a = dates.first, let b = dates.last else { return "Today" }
        if a == b { return a == today ? "Today" : TrainMore.dayFull[Day.weekdayMon0(a)] }
        return "\(TrainMore.dayShort[Day.weekdayMon0(a)]) to \(TrainMore.dayShort[Day.weekdayMon0(b)])"
    }

    // MARK: the days themselves

    struct Maker {
        let records: RecordBag, day: AppDay, content: EngineContent
        var bag: RecordBag
        var writes: [RecordWrite] = []
        var before: [(key: String, was: JSONValue?)] = []
        /// The days with a session made easy.
        var eased: [String] = []
        init(records: RecordBag, day: AppDay, content: EngineContent) { self.records = records; self.day = day; self.content = content; bag = records }

        mutating func put(_ k: String, _ v: JSONValue?) {
            if !before.contains(where: { $0.key == k }) { before.append((k, bag[k])) }
            bag.set(k, v); writes.append((k, v))
        }
        /// What was put so far is how things stand, not something to put back.
        mutating func forget() { before = [] }

        func hasRace(_ d: String) -> Bool { ["am", "pm"].contains { bag.object("weekplan:\(d):\($0)")?.object("details")?.string("runType") == "race" } }

        /// Puts back what `o` keeps from `t` on, unless it was changed since. True when something was.
        mutating func restore(_ o: JSONObject, from t: String) -> Bool {
            var changed: Set<String> = [], done: Set<String> = []
            // Newest first: a day that held more than one (planned again meanwhile) goes back to the last.
            for e in (o.objects("before") ?? []).reversed() {
                guard let k = e.string("key"), let p = k.split(separator: ":").dropFirst().first, String(p) >= t, !done.contains(k) else { continue }
                guard AutoAdjust.same(bag[k], e["now"]) else { if k.hasPrefix("weekplan:") { changed.insert(k) }; continue }
                done.insert(k)
                put(k, e["was"].flatMap { $0 == .null ? nil : $0 })
            }
            return !changed.subtracting(done).isEmpty
        }
        func open(from a: String, to b: String) -> [String] {
            var l: [String] = [], d = a
            while d < b { l.append(d); d = Day.shift(d, 1) }
            return PlanKeep.openDates(l, today: day.today, records: records)
        }

        mutating func rest(_ d: String, _ why: Reason) {
            for s in ["am", "pm"] where bag["weekplan:\(d):\(s)"] != nil { put("weekplan:\(d):\(s)", nil) }
            if bag["dayoff:\(d)"] == nil {
                // An unwell day off counts as one for the streak (RecoverModel.frozenWeek).
                let o = ProgramMore.dayOff(d, nowMs: day.nowMs)
                var v = o.value?.object ?? JSONObject()
                v["reason"] = .string(why.rawValue)
                put(o.key, .object(v))
            }
        }
        mutating func ease(from a: String, to b: String) {
            open(from: a, to: b).forEach { ease($0) }
        }
        mutating func ease(_ d: String) {
            for s in ["am", "pm"] {
                let k = "weekplan:\(d):\(s)"
                guard let b = bag.object(k), let e = easy(b, date: d, slot: s) else { continue }
                put(k, .object(e))
                if !eased.contains(d) { eased.append(d) }
            }
        }
        /// Half the sets at the same weights, or an easy run at 60% of the distance. Nil: nothing to make easier.
        func easy(_ b: JSONObject, date: String, slot: String) -> JSONObject? {
            guard let d0 = b.object("details"), d0.bool(EaseOff.mark) != true else { return nil }
            if b.string("type") == "strength" {
                var d = d0, out = b
                guard d.bool("deloadApplied") != true, d.bool("metcon") != true, var ex = d.objects("exercises"), !ex.isEmpty else { return nil }
                let sets = EasyWeek.lighter(ex.map { $0.number("sets") }, cut: content.planConstants["DELOAD_CUT"].number)
                for i in ex.indices { if let s = sets[i] { ex[i]["sets"] = .number(JSONNumber(s)) } }
                d["exercises"] = .array(ex.map { .object($0) })
                d.setBool("deloadApplied", true); d.setBool(EaseOff.mark, true); d.setBool(PlanKeep.mark, true)
                out["details"] = .object(d)
                return out
            }
            guard b.string("type") == "run", d0.string("runType") != "race", d0.bool("walkRun") != true else { return nil }
            var w = AutoAdjust.Work(bag: bag, today: date, nowMs: day.nowMs)
            _ = AutoAdjust.downgrade(&w, slot: slot, content: content)
            if let km = w.block(date, slot)?.object("details")?.number("distanceKm"), km > 2 {
                _ = AutoAdjust.shorten(&w, slot: slot, km: max(2, JS.round(km * EaseOff.runShare * 2) / 2))
            }
            guard var out = w.block(date, slot), var d = out.object("details"), !AutoAdjust.same(.object(out), .object(b)) else { return nil }
            d.setBool(EaseOff.mark, true); d.setBool(PlanKeep.mark, true)
            out["details"] = .object(d)
            return out
        }

        mutating func done(_ why: Reason, from: String, back: String, full: String, replanned: Bool = false) -> [RecordWrite] {
            let kept: [JSONValue] = before.map { b in
                .object(JSONObject([("key", .string(b.key)), ("was", b.was ?? .null), ("now", bag[b.key] ?? .null)]))
            }
            var o = JSONObject([("reason", .string(why.rawValue)), ("from", .string(from)), ("back", .string(back)), ("full", .string(full)), ("before", .array(kept))])
            if replanned { o.setBool(EaseOff.replannedMark, true) }
            return LogSheet.withMirrors(writes, records: records) + [(key: EaseOff.key, value: .object(o))]
        }
        /// The writes, and a record of what they replaced under `k` (No gym keeps its own).
        func kept(_ k: String, _ o: JSONObject) -> [RecordWrite] {
            var o = o
            o["before"] = .array(before.map { b in .object(JSONObject([("key", .string(b.key)), ("was", b.was ?? .null), ("now", bag[b.key] ?? .null)])) })
            return LogSheet.withMirrors(writes, records: records) + [(key: k, value: .object(o))]
        }
        func finished() -> [RecordWrite] { LogSheet.withMirrors(writes, records: records) + [(key: EaseOff.key, value: nil)] }
    }
}

/* Not feeling 100% and No gym at once: each keeps what the days held when it began, so the one begun second holds
   the first one's sessions. Ending or changing the first takes the second off, does its work, and lays it again. */
enum Layers {
    /// Whether `top` began over `low`: it keeps a session the way `low` left it.
    static func lies(_ top: String, over low: String, _ records: RecordBag) -> Bool {
        func list(_ k: String) -> [JSONObject] { records.object(k)?.objects("before") ?? [] }
        let left = list(low)
        return list(top).contains { e in
            guard let k = e.string("key"), k.hasPrefix("weekplan:") else { return false }
            return left.contains { l in l.string("key") == k && AutoAdjust.same(e["was"].flatMap { $0 == .null ? nil : $0 }, l["now"].flatMap { $0 == .null ? nil : $0 }) }
        }
    }
    /// `act` on `low` with `top` lifted off. Nil when nothing lies over it.
    static func under(_ low: String, over top: String, day: AppDay, records: RecordBag, content: EngineContent, _ act: (RecordBag) -> ProgramMore.Outcome?) -> ProgramMore.Outcome? {
        guard top == EaseOff.key ? EaseOff.spell(day: day, records: records) != nil : NoGym.spell(day: day, records: records) != nil,
              lies(top, over: low, records), let o = records.object(top) else { return nil }
        func with(_ w: [RecordWrite], _ r: RecordBag) -> RecordBag { var b = r; for x in w { b.set(x.key, x.value) }; return b }
        var m = EaseOff.Maker(records: records, day: day, content: content)
        _ = m.restore(o, from: day.today)
        let off: [RecordWrite] = LogSheet.withMirrors(m.writes, records: records) + [(key: top, value: nil)]
        let bare = with(off, records)
        guard let a = act(bare), !a.isError else { return nil }
        let mid = with(a.writes, bare)
        let on = top == EaseOff.key ? EaseOff.again(o, day: day, records: mid, content: content) : NoGym.again(o, day: day, records: mid, content: content)
        let w = EaseOff.last(off + a.writes + on)
        return .init(writes: w, undo: w.map { ($0.key, records[$0.key]) }, message: a.message, isError: false)
    }
}

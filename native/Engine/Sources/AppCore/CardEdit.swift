import Foundation
import Engine
import StoreCore

/* The back of Train's Strength card: today's lifts, changed there. Before anything is entered the
   change is to today's plan (marked yours, so a replan leaves it); once the log sheet has a draft it
   is to that draft, sets already logged kept, just as the sheet writes it. */
public enum CardEdit {
    public enum Change: Equatable { case swap(to: String), remove, add(String), moreSets, fewerSets }

    /// A planned or started lifting session not saved yet.
    public static func open(_ t: Today) -> Bool {
        t.sessionType == "strength" && t.loggedKey == nil && (drafted(t) || (t.block?.string("type") == "strength" && !t.plannedExercises.isEmpty))
    }
    static func drafted(_ t: Today) -> Bool { t.records.object("logdraft:\(t.day.today):\(t.slot)") != nil }

    /// The lifts as the log sheet will open them.
    static func lines(_ t: Today, _ rows: [TrainScreen.Row]) -> [TodayCard.Line] {
        let s = LogSheet(t)
        return s.lifts.map { l in
            var e = l.exercise
            e["sets"] = .number(Double(l.work.count))
            let row = rows.first { Today.histKey($0.name) == Today.histKey(l.name) }
            let kg: Double? = l.work.first { !$0.done }?.weight ?? l.work.first?.weight
            return TodayCard.Line(name: l.name, dose: TrainScreen.liftDose(e), weight: kg.flatMap { $0 > 0 ? l.weightWords($0) : nil } ?? row?.weight,
                                  why: l.whyNow, done: l.work.filter(\.done).count, sets: l.work.count)
        }
    }

    /// The names Add and Swap leave out: one lift is in a session once.
    public static func has(_ t: Today, _ name: String) -> Bool {
        LogSheet(t).lifts.contains { Today.histKey($0.name) == Today.histKey(name) }
    }

    /// The writes and what the toast says; nil when it can't be done (the last lift, a logged set,
    /// a lift already there). `lift` is its place on the card, `name` what the card showed there.
    public static func apply(_ c: Change, lift i: Int, name: String, to t: Today, nowMs: Double) -> (writes: [RecordWrite], say: String)? {
        guard open(t) else { return nil }
        var s = LogSheet(t)
        var at = i
        if case .add(let n) = c {
            guard !n.trimmingCharacters(in: .whitespaces).isEmpty, !has(t, n) else { return nil }
            at = s.lifts.count
        } else {
            guard s.lifts.indices.contains(i), Today.histKey(s.lifts[i].name) == Today.histKey(name) else { return nil }
        }
        if case .swap(let to) = c { guard !to.trimmingCharacters(in: .whitespaces).isEmpty, !has(t, to) else { return nil } }
        if c == .remove, s.lifts.count < 2 { return nil }
        let say: String
        switch c {
        case .swap(let to): s.swapLift(at, to: to); say = name + " \u{2192} " + to
        case .remove: _ = s.removeLift(at); say = name + " removed"
        case .add(let n): s.addLift(n); say = n + " added"
        case .moreSets:
            guard s.lifts[at].work.count < 10 else { return nil }
            s.addSet(lift: at); say = setsWords(s.lifts[at])
        case .fewerSets:
            // The last working set, unless it is logged or the only one.
            guard s.lifts[at].work.count > 1, let si = s.lifts[at].sets.lastIndex(where: { !$0.warm }), !s.lifts[at].sets[si].done,
                  s.deleteSet(lift: at, set: si) != nil else { return nil }
            say = setsWords(s.lifts[at])
        }
        if drafted(t) { return (s.draftRecords(nowMs: nowMs, live: t.records), say) }
        return plan(c, at: at, s, t).map { ($0, say) }
    }

    private static func setsWords(_ l: LogSheet.Lift) -> String {
        let n = l.work.count
        return "\(l.name): \(n) set\(n == 1 ? "" : "s")"
    }

    /// Nothing entered yet: today's plan itself.
    private static func plan(_ c: Change, at i: Int, _ s: LogSheet, _ t: Today) -> [RecordWrite]? {
        let day = t.day.today, key = "weekplan:\(day):\(t.slot)"
        guard var v = t.records.object(key), var d = v.object("details"), var list = d["exercises"]?.array else { return nil }
        if case .swap(let to) = c {
            let item = LiftSwap.Item(date: day, slot: t.slot, k: i, name: list.indices.contains(i) ? list[i].object?.string("name") ?? "" : "", area: nil)
            return LiftSwap.swap(item, to: to, records: t.records, content: t.content).map { PlanKeep.marking($0.writes) }
        }
        if case .add = c {
            guard let l = s.lifts.last else { return nil }
            list.append(.object(l.exercise))
        } else {
            guard list.indices.contains(i), var e = list[i].object else { return nil }
            if c == .remove { list.remove(at: i) }
            else {
                let n = s.lifts[i].work.count
                e["sets"] = .number(Double(n))
                // One entry a set, where the plan has them.
                for f in ["repsPerSet", "weightPerSet"] {
                    guard let a = e[f]?.array, let last = a.last else { continue }
                    e[f] = .array((0..<n).map { $0 < a.count ? a[$0] : last })
                }
                list[i] = .object(e)
            }
        }
        d["exercises"] = .array(list); v["details"] = .object(d)
        return LogSheet.withMirrors(PlanKeep.marking([(key, .object(v))]), records: t.records)
    }
}

import Foundation
import Engine
import StoreCore

/* LOG THE SET FROM THE LOCK SCREEN. During a rest the session's Live Activity shows the set to do
   next and two buttons: Log (the set as planned) and +30 s. Every decision is here: which set is
   next, what the button says, what a press does to the draft and what the Lock Screen shows after
   it. The app's own tick goes through the same `tick`, so the two can never disagree; the intent
   and the widget only carry these values about (App/LockSession.swift, Widget/SessionLiveActivity).

   A press names its set (the day, the slot, the lift and the set's place), so one that arrives twice,
   or after the app has moved on, logs nothing the Lock Screen did not show. */
public struct LockState: Equatable {
    /// The set the Lock Screen offers to log.
    public struct Up: Equatable {
        /// The lift it belongs to, and the set's place among that lift's sets.
        public var lift: String
        public var set: Int
        /// "Set 3 of 4"
        public var setLine: String
        /// "Next: 85 kg × 5"
        public var next: String
        /// "Log 85 × 5"
        public var button: String
        /// What VoiceOver says for the button: "Log set 3 of 4, Back Squat, 85 kg × 5".
        public var spoken: String
    }
    /// Nil: every set of the session is in.
    public var up: Up?
    /// "Last set done. Open to finish.", once nothing is left.
    public var done: String?
    /// The session: its day and slot, which a press sends back.
    public var day: String
    public var slot: String

    public static let finished = "Last set done. Open to finish."
}

extension LogSheet {
    /// After a set of lift `li`: the set that comes next, as the cards move: the other half of a
    /// superset, else this lift's own next set, else the first set of the next lift with one to do
    /// (then an earlier lift left open). Nil: the session's sets are all in.
    public func upNext(after li: Int) -> (lift: Int, set: Int)? {
        guard lifts.indices.contains(li) else { return next }
        if let s = warmNext(li) { return (li, s) }
        if let p = pairs[lifts[li].name], let j = lifts.firstIndex(where: { $0.name == p.to }),
           let s = lifts[j].sets.firstIndex(where: { !$0.done }) { return (j, s) }
        if let s = nextSet(lift: li) { return (li, s) }
        let to = liftAfter(li)
        return nextSet(lift: to).map { (to, $0) }
    }

    /// The Lock Screen's words for the set at `n` (nil: nothing left).
    public func lockState(_ n: (lift: Int, set: Int)?) -> LockState {
        let day = today.day.today, slot = today.slot
        guard let n, lifts.indices.contains(n.lift), lifts[n.lift].sets.indices.contains(n.set) else {
            return LockState(up: nil, done: LockState.finished, day: day, slot: slot)
        }
        let l = lifts[n.lift], x = l.sets[n.set]
        // "85 kg × 5", "8 reps", "40 s", "7.3 m"; and the same without the unit a button has no room for.
        let reps: String? = x.reps.map { JS.str($0) + (l.isHold ? " s" : "") }
        var full = "", short = ""
        if let w = x.weight, w > 0 {
            full = l.weightWords(w) + (reps.map { " \u{00D7} " + $0 } ?? "")
            short = (l.resultUnit == nil ? units.weightNumber(w) : l.weightWords(w)) + (reps.map { " \u{00D7} " + $0 } ?? "")
        } else if let r = x.reps {
            full = l.repWords(r); short = full
        }
        let setLine = l.setWords(n.set)
        let name = l.name.isEmpty ? "Set" : l.name
        return LockState(up: .init(lift: l.name, set: n.set, setLine: setLine,
                                   next: full.isEmpty ? "Next: " + setLine.lowercased() : "Next: " + full,
                                   button: short.isEmpty ? "Log set" : "Log " + short,
                                   spoken: (["Log " + setLine.lowercased(), name] + (full.isEmpty ? [] : [full])).joined(separator: ", ")),
                         done: nil, day: day, slot: slot)
    }

    /// What a tick did: the draft to write, the rest it starts (nil: none, and a running one stops),
    /// the Live Activity's lines for the set, and the set that comes next.
    public struct Tick {
        public var writes: [RecordWrite]
        public var restSeconds: Double?
        public var lines: LiveSessionText.Lines?
        public var next: (lift: Int, set: Int)?
        public var lock: LockState
    }

    /// A set ticked done, in the app or from the Lock Screen: the one path. Nil when there is no such
    /// set or it is already done (nothing changes).
    public mutating func tick(lift li: Int, set si: Int, nowMs: Double, picked: Double?, live: RecordBag? = nil) -> Tick? {
        guard lifts.indices.contains(li), lifts[li].sets.indices.contains(si), !lifts[li].sets[si].done else { return nil }
        lifts[li].sets[si].done = true
        let rest: Double? = restsAfter(lift: li) ? restSeconds(lift: li, picked: picked, warm: lifts[li].sets[si].warm, set: si) : nil
        let n = upNext(after: li)
        return Tick(writes: draftRecords(nowMs: nowMs, live: live), restSeconds: rest, lines: liveLines(lift: li, set: si, next: n), next: n, lock: lockState(n))
    }
}

public enum LockLog {
    /// A second press within half a second is the same press (the log bar's rule).
    public static let repeatMs = 500.0
    public static func isRepeat(nowMs: Double, lastMs: Double?) -> Bool {
        guard let last = lastMs else { return false }
        return nowMs - last <= repeatMs
    }

    /// The lifting session a press belongs to, read from the records as the log sheet reads it: the
    /// day's own (the card's Start) when that is the slot, else the slot asked for. Nil when that slot
    /// holds no lifting session to log (it was saved, or is another kind now).
    public static func today(day: AppDay, records: RecordBag, content: EngineContent, slot: String) -> Today? {
        guard slot == "am" || slot == "pm", KeyCatalog.isRealDate(day.today) else { return nil }
        let own = Today(day: day, records: records, content: content, sessionType: "strength")
        let t = own.slot == slot ? own : Today(day: day, records: records, content: content, sessionType: "strength", slot: slot)
        guard t.sessionType == "strength", t.slot == slot, t.loggedKey == nil else { return nil }
        return t
    }

    public struct Logged {
        /// The draft as the app writes it after a tick (logdraft:, and logging: with the first set).
        public var writes: [RecordWrite]
        /// The rest the set starts (nil: none).
        public var restSeconds: Double?
    }
    /// The press: the named set of the named lift ticked, through `LogSheet.tick`. Nil when the lift
    /// is not on the sheet, the set is not there or is already in: nothing is logged.
    public static func log(_ t: Today, lift: String, set: Int, nowMs: Double, picked: Double?) -> Logged? {
        guard t.sessionType == "strength", t.editKey == nil else { return nil }
        var s = LogSheet(t)
        let k = Today.histKey(lift)
        guard let li = s.lifts.firstIndex(where: { Today.histKey($0.name) == k }),
              let done = s.tick(lift: li, set: set, nowMs: nowMs, picked: picked) else { return nil }
        return Logged(writes: done.writes, restSeconds: done.restSeconds)
    }

    public struct Shown: Equatable {
        public var title: String
        /// The set the press named is in the draft.
        public var isIn: Bool
        public var lines: LiveSessionText.Lines?
        public var lock: LockState
        /// The next set's place on the sheet, for the app's log bar.
        public var nextLift: Int?, nextSet: Int?
    }
    /// What the Lock Screen shows for the session as the records now hold it, after the named set:
    /// read back from the draft, so it never says more than was kept.
    public static func shown(_ t: Today, lift: String, set: Int) -> Shown {
        let s = LogSheet(t)
        let k = Today.histKey(lift)
        guard let li = s.lifts.firstIndex(where: { Today.histKey($0.name) == k }) else {
            return Shown(title: s.title, isIn: false, lines: nil, lock: s.lockState(s.next), nextLift: s.next?.lift, nextSet: s.next?.set)
        }
        let isIn = s.lifts[li].sets.indices.contains(set) && s.lifts[li].sets[set].done
        // Not in (the write failed, or the set is gone): the same set is still the one to do.
        let n: (lift: Int, set: Int)? = isIn || !s.lifts[li].sets.indices.contains(set) ? s.upNext(after: li) : (li, set)
        let at = isIn ? set : s.lifts[li].lastDone
        return Shown(title: s.title, isIn: isIn, lines: at.flatMap { s.liveLines(lift: li, set: $0, next: n) }, lock: s.lockState(n), nextLift: n?.lift, nextSet: n?.set)
    }

    /// +30 s: the rest's new end (epoch ms), or nil when no rest is running (nothing to add to).
    public static func addThirty(endsMs: Double?, nowMs: Double) -> Double? {
        guard let e = endsMs, e > nowMs else { return nil }
        return e + 30_000
    }
}

import Foundation
import Engine
import StoreCore

/* A LIFTING SESSION NEVER FINISHED. Its ticked sets wait in logdraft:<date>:<slot>; the old app
   dropped them after a few days without a word. When the app opens on a later day, those sets are
   saved to the day they were done, with Undo. */
public enum UnfinishedSession {
    /// Not while it may still be going (a session that runs past midnight).
    static let quietMs = 4.0 * 3_600_000

    public struct Found {
        public var writes: [RecordWrite]
        /// Undo: everything as it was, and the draft marked so it is not saved again.
        public var undo: [RecordWrite]
        public var say: String
    }

    public static func find(day: AppDay, records: RecordBag, content: EngineContent) -> Found? {
        var bag = records
        var writes: [RecordWrite] = [], names: [(day: String, sets: Int)] = [], drafts: [String] = []
        for k in records.keys(prefix: "logdraft:").sorted() {
            let p = k.split(separator: ":").map(String.init)
            guard p.count == 3, ["am", "pm"].contains(p[2]), KeyCatalog.isRealDate(p[1]), p[1] < day.today,
                  let o = records.object(k), o.bool("left") != true else { continue }
            let d = p[1], slot = p[2]
            // The plan of a day since changed to another kind: nothing to save it as.
            let type = records.object("weekplan:\(d):\(slot)")?.string("type")
            guard type == nil || type == "strength",
                  Today.findLoggedSession(records, date: d, slot: slot, type: "strength") == nil else { continue }
            // When it ended: the last change to the draft, else its start, else that noon.
            let noon = Double(Day.number(d) ?? 0) * 86_400_000 + 12 * 3_600_000 - Double(day.timeZone.secondsFromGMT(for: Date(timeIntervalSince1970: day.nowMs / 1000))) * 1000
            let end = o.object("sheet")?.number("at") ?? LogSheet.startedAt(records, date: d, slot: slot) ?? noon
            guard day.nowMs - end >= quietMs else { continue }
            let s = LogSheet(Today(day: AppDay(today: d, nowMs: end, timeZone: day.timeZone), records: bag, content: content, sessionType: "strength", slot: slot))
            let n = s.doneSets
            guard n > 0, s.watch == nil else { continue }
            let w = s.saveRecords(nowMs: end, moveWeek: false)
            for x in w { bag.set(x.key, x.value) }
            writes += w; names.append((d, n)); drafts.append(k)
        }
        guard !writes.isEmpty else { return nil }
        var undo: [RecordWrite] = [], seen: Set<String> = []
        for w in writes where seen.insert(w.key).inserted {
            guard drafts.contains(w.key), var o = records.object(w.key) else { undo.append((w.key, records[w.key])); continue }
            o["left"] = .bool(true)
            undo.append((w.key, .object(o)))
        }
        let sets = names.reduce(0) { $0 + $1.sets }
        let days = Set(names.map(\.day))
        let when = days.count > 1 ? "earlier sessions" : names[0].day == Day.shift(day.today, -1) ? "yesterday\u{2019}s session" : "\(ProgramMore.dateWords(names[0].day, today: day.today))\u{2019}s session"
        return Found(writes: writes, undo: undo, say: "Saved \(sets) set\(sets == 1 ? "" : "s") from \(when)")
    }
}

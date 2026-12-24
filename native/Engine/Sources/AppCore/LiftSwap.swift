import Foundation
import Engine
import StoreCore

/* The Exercise library's "Swap a lift in your plan" (openExerciseLibrary, openPlannedLiftPicker,
   swapPlannedLift): a lift planned in the next two weeks, on a day not yet trained, swapped for
   another one. Same muscle first, or search; the new lift starts with no weight (the first set
   finds it), and the day's mirror (planned_session) follows. */
public enum LiftSwap {
    public struct Item: Equatable, Identifiable {
        public var date: String, slot: String, k: Int, name: String, area: String?
        public var id: String { "\(date):\(slot):\(k)" }
    }
    public struct Row: Equatable, Identifiable {
        public var key: String, name: String, sub: String, haystack: String
        /// One of the catalogue's: found by searching, never offered as a same-muscle suggestion.
        public var more = false
        public var id: String { key }
    }

    static func histKey(_ s: String) -> String { s.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }

    /// upcomingPlannedLifts: today and the 13 days after, sessions already done left out. (The old app
    /// left out the whole day: a run saved in the morning took the evening's lifts with it.)
    public static func upcoming(day: AppDay, records: RecordBag) -> [Item] {
        var out: [Item] = []
        for i in 0..<14 {
            let d = Day.shift(day.today, i)
            for s in ["am", "pm"] where Today.findLoggedSession(records, date: d, slot: s, type: "strength") == nil {
                guard let b = records.object("weekplan:\(d):\(s)"), b.string("type") == "strength",
                      let exs = b.object("details")?["exercises"]?.array else { continue }
                for (k, e) in exs.enumerated() {
                    guard let o = e.object, let n = o.string("name"), !n.isEmpty else { continue }
                    out.append(Item(date: d, slot: s, k: k, name: n, area: o.string("area")))
                }
            }
        }
        return out
    }

    /// buildExSuggestIndex: the lifts you have logged, most sessions first, then the library.
    public static func index(records: RecordBag, content: EngineContent) -> [Row] {
        struct Seen { var name: String; var sessions: Int; var last: String }
        var by: [String: Seen] = [:]
        for k in records.keys(prefix: "training:") {
            guard let s = records.object(k) else { continue }
            let date = s.string("date") ?? ""
            for e in s.objects("exercises") ?? [] {
                let n = e.string("name") ?? "", key = histKey(n)
                guard !key.isEmpty else { continue }
                var r = by[key] ?? Seen(name: n, sessions: 0, last: "")
                r.sessions += 1
                if r.last.isEmpty || date > r.last { r.last = date; r.name = n }
                by[key] = r
            }
        }
        var aliasOf: [String: String] = [:]
        for id in content.libraryOrder { if let x = content.library[id] { aliasOf[histKey(x.name)] = x.aliases.joined(separator: " ") } }
        for x in content.catalog.items { aliasOf[histKey(x.name)] = x.aliases.joined(separator: " ") }
        var rows = by.map { k, r in
            Row(key: k, name: r.name, sub: "\(r.sessions) session\(r.sessions == 1 ? "" : "s")", haystack: (k + " " + (aliasOf[k] ?? "")).lowercased())
        }
        let count = Dictionary(uniqueKeysWithValues: by.map { ($0.key, $0.value.sessions) })
        rows.sort { a, b in
            let ca = count[a.key] ?? 0, cb = count[b.key] ?? 0
            if ca != cb { return ca > cb }
            return a.name.localizedCompare(b.name) == .orderedAscending
        }
        var seen = Set(rows.map(\.key))
        for id in content.libraryOrder {
            guard let x = content.library[id] else { continue }
            let key = histKey(x.name)
            if key.isEmpty || seen.contains(key) { continue }
            seen.insert(key)
            let area = x.area.flatMap { content.planConstants["BODY_AREAS"][$0].str } ?? ""
            rows.append(Row(key: key, name: x.name, sub: area, haystack: (key + " " + x.aliases.joined(separator: " ")).lowercased()))
        }
        for x in content.catalog.items {
            let key = histKey(x.name)
            if seen.contains(key) { continue }
            seen.insert(key)
            rows.append(Row(key: key, name: x.name, sub: content.planConstants["BODY_AREAS"][x.area].str ?? "",
                            haystack: (key + " " + x.aliases.joined(separator: " ")).lowercased(), more: true))
        }
        return rows
    }

    /// The library's list for a lift being swapped: the search, or with none the lifts for the
    /// same muscle (not the lift itself). At most 40.
    public static func choices(_ rows: [Row], for target: Item, query: String, content: EngineContent) -> [Row] {
        let t = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        func libArea(_ name: String) -> String? { content.about(name)?.area }
        let ta = libArea(target.name) ?? target.area
        var out = rows
        if !t.isEmpty { out = out.filter { $0.haystack.contains(t) || ExerciseCatalog.matches($0.haystack, t) } }
        else if let ta, !ta.isEmpty {
            out = out.filter { r in !r.more && libArea(r.name) == ta && histKey(r.name) != histKey(target.name) }
        }
        return Array(out.prefix(40))
    }

    /// swapPlannedLift: the writes (the block and its mirror) and the toast, or nil when the lift
    /// is no longer there.
    public static func swap(_ item: Item, to name: String, records: RecordBag, content: EngineContent) -> (writes: [RecordWrite], say: String)? {
        let key = "weekplan:\(item.date):\(item.slot)"
        guard var v = records.object(key), var d = v.object("details"), var exs = d["exercises"]?.array,
              exs.indices.contains(item.k), var ex = exs[item.k].object else { return nil }
        let was = ex.string("name") ?? ""
        let g = content.guess(name), own = content.catalog[name]
        ex["name"] = .string(name)
        if let p = own?.area ?? g?.primary, !p.isEmpty { ex["area"] = .string(p) }
        ex["secondaryArea"] = .string(own?.secondaryArea ?? g?.secondary ?? "")
        if let m = own?.movement ?? g?.movement, !m.isEmpty { ex["movement"] = .string(m) }
        if let id = g?.exerciseId, !id.isEmpty { ex["exerciseId"] = .string(id) } else { ex["exerciseId"] = nil }
        ex["weight"] = .null
        // The old lift's own load, test and wording do not carry over.
        for f in ["coachKg", "isTest", "prescription"] { ex[f] = nil }
        if let w = ex["weightPerSet"]?.array { ex["weightPerSet"] = .array(w.map { _ in .null }) }
        exs[item.k] = .object(ex)
        d["exercises"] = .array(exs)
        v["details"] = .object(d)
        let w: [RecordWrite] = [(key, .object(v))]
        return (LogSheet.withMirrors(w, records: records), was + " \u{2192} " + name)
    }
}

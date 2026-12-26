import Foundation
import StoreCore
import Engine

/* The sport you play, set on Program: which sport, whether it is in season, and for each day of
   the week whether you train or play. Saved as settings:sports in the shape the planner reads
   ({"soccer": {"on": true, "season": "in", "days": ["Tue"], "gameDays": ["Sat"]}}). One sport is
   on at a time here; a sport switched off keeps its days for next time. */
public struct SportSetup: Equatable {
    public struct Choice: Equatable, Identifiable { public var id: String; public var label: String; public var game: String }
    public var choices: [Choice]
    /// The sport that is on, or nil for none.
    public var key: String?
    public var inSeason = false
    /// "train" or "play", by weekday. A day with neither is not in it.
    public var kinds: [String: String] = [:]

    public init(day: AppDay, records: RecordBag, content: EngineContent) {
        let p = PlanBridge.planner(records, content: content, today: day.today)
        choices = p.sportChoices().map { Choice(id: $0.key, label: $0.label, game: $0.game) }
        if let now = p.sportNow() {
            key = now.key; inSeason = now.inSeason
            for d in now.train { kinds[d] = "train" }
            for d in now.play { kinds[d] = "play" }
        }
    }

    public var label: String { choices.first { $0.id == key }?.label ?? "None" }
    /// "Soccer · trains Tue, Thu · plays Sat", or "None".
    public var summary: String {
        guard key != nil else { return "None" }
        let t = ProgramSetup.weekdays.filter { kinds[$0] == "train" }, g = ProgramSetup.weekdays.filter { kinds[$0] == "play" }
        return ([label, t.isEmpty ? nil : "train \(t.joined(separator: ", "))", g.isEmpty ? nil : "play \(g.joined(separator: ", "))"] as [String?])
            .compactMap { $0 }.joined(separator: " \u{00B7} ")
    }

    /// Picks a sport (nil for none). Its saved days come back; another sport's days do not carry over.
    public mutating func pick(_ k: String?, records: RecordBag) {
        key = k; kinds = [:]; inSeason = false
        guard let k, let o = records.object("settings:sports")?.object(k) else { return }
        inSeason = o.string("season") == "in"
        let play = o.strings("gameDays") ?? []
        for d in o.strings("days") ?? [] where !play.contains(d) { kinds[d] = "train" }
        for d in play { kinds[d] = "play" }
    }
    /// A tap on a day's Train or Play: sets it, or clears it when it is already that.
    public mutating func tap(_ weekday: String, _ kind: String) { kinds[weekday] = kinds[weekday] == kind ? nil : kind }

    /// settings:sports after this is saved: the chosen sport on with its days, every other off.
    public func record(_ records: RecordBag) -> JSONValue {
        var all = records.object("settings:sports") ?? JSONObject()
        for k in all.keys where k != key { if var o = all.object(k) { o.setBool("on", false); all[k] = .object(o) } }
        if let key {
            var o = all.object(key) ?? JSONObject()
            o.setBool("on", true)
            o.setString("season", inSeason ? "in" : "off")
            o.setStrings("days", ProgramSetup.weekdays.filter { kinds[$0] == "train" })
            o.setStrings("gameDays", ProgramSetup.weekdays.filter { kinds[$0] == "play" })
            all[key] = .object(o)
        }
        return .object(all)
    }
    /// The write, or none when nothing changed.
    public func saveWrites(_ records: RecordBag) -> [(key: String, value: JSONValue?)] {
        let r = record(records)
        return records["settings:sports"] == r || (records["settings:sports"] == nil && key == nil) ? [] : [("settings:sports", r)]
    }
}

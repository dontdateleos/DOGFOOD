import Foundation
import Engine
import StoreCore

/* The records as the planner reads them (window.storage in the app), and what a planner run
   changed, as record writes. A bare string setting ({"__raw": …} in the records) is a string to
   the planner, as storage.get gives it in the app. */
public enum PlanBridge {
    public static func value(_ j: JSONValue) -> Plan.V {
        if let raw = BackupFile.rawString(j) { return .str(raw) }
        switch j {
        case .null: return .null
        case .bool(let b): return .bool(b)
        case .number(let n): return .num(n.double)
        case .string(let s): return .str(s)
        case .array(let a): return .arr(a.map(value))
        case .object(let o):
            var out = Plan.Obj()
            for m in o { out[m.key] = value(m.value) }
            return .obj(out)
        }
    }

    /// nil for undefined (a field JSON.stringify leaves out).
    public static func json(_ v: Plan.V) -> JSONValue? {
        switch v {
        case .undef: return nil
        case .null: return .null
        case .bool(let b): return .bool(b)
        case .num(let d): return .number(d)
        case .str(let s): return .string(s)
        case .arr(let a): return .array(a.map { json($0) ?? .null })
        case .obj(let o):
            var out = JSONObject()
            for (k, x) in o.entries { if let j = json(x) { out[k] = j } }
            return .object(out)
        }
    }

    public static func stored(_ records: RecordBag) -> [String: Plan.V] {
        var s: [String: Plan.V] = [:]
        for k in records.keys { s[k] = planValue(k, records[k]!) }
        // Lifts or runs asked for by count on Plan the week, with no goal of that kind: the planner
        // reads one kept-up goal for them, last in the list. The record is never rewritten.
        let setup = records.object("settings:trainingSetup")
        let lifts = setup?.number("liftsPerWeek") ?? 0, runs = setup?.number("runsPerWeek") ?? 0
        if lifts > 0 || runs > 0 {
            for k in records.keys where k.hasPrefix("goals:") {
                guard case .obj(var o) = s[k]!, case .arr(var list) = o["list"], !list.isEmpty else { continue }
                if runs > 0, !list.contains(where: { $0["type"] == "running" }) {
                    list.append(["type": "running", "role": "maintenance", "isMaintenance": true, "implied": true])
                }
                if lifts > 0, !list.contains(where: { ["strength", "hypertrophy"].contains($0["type"].text) }) {
                    list.append(["type": "hypertrophy", "role": "maintenance", "isMaintenance": true, "implied": true])
                }
                o["list"] = .arr(list); s[k] = .obj(o)
            }
        }
        return s
    }

    /// A record as the planner reads it. "Just stay fit" (general_fitness) is a goal the planner
    /// has no week for, so it reads it as what it means: lifting for muscle in the goal's own
    /// place, and running kept up beside it. The record itself is never rewritten (`changes`).
    static func planValue(_ key: String, _ j: JSONValue) -> Plan.V {
        let v = value(j)
        guard key.hasPrefix("goals:"), case .obj(var o) = v, case .arr(let list) = o["list"],
              list.contains(where: { $0["type"] == "general_fitness" }) else { return v }
        var out: [Plan.V] = []
        for g in list {
            guard g["type"] == "general_fitness", case .obj(var lift) = g else { out.append(g); continue }
            lift["type"] = "hypertrophy"; lift["stayFit"] = true
            out.append(.obj(lift))
            if !list.contains(where: { $0["type"] == "running" }) {
                out.append(["type": "running", "role": "maintenance", "isMaintenance": true, "stayFit": true, "stayFitSecond": true])
            }
        }
        o["list"] = .arr(out)
        return .obj(o)
    }

    /// A goals record the planner hands back, with "Just stay fit" as it was saved.
    static func stayFitBack(_ v: Plan.V) -> Plan.V {
        guard case .obj(var o) = v, case .arr(let list) = o["list"], list.contains(where: { $0["stayFit"].truthy || $0["implied"].truthy }) else { return v }
        o["list"] = .arr(list.filter { !$0["stayFitSecond"].truthy && !$0["implied"].truthy }.map { g in
            guard g["stayFit"].truthy, case .obj(var x) = g else { return g }
            x["type"] = "general_fitness"; x["stayFit"] = .undef
            return .obj(x)
        })
        return .obj(o)
    }

    /// Tests against the old app's recorded plans turn this on (Planner.webRules). The app never does.
    nonisolated(unsafe) public static var webRules = false

    public static func planner(_ records: RecordBag, content: EngineContent, today: String) -> Plan.Planner {
        let p = Plan.Planner(constants: content.planConstants, libraries: content.planLibraries, stored: stored(records), today: today)
        p.webRules = webRules
        p.recoveryOff = !Sections.recoverOn(records)
        return p
    }

    /// What the planner wrote or deleted, against the records it started from. A value the
    /// planner left equal keeps its stored text.
    public static func changes(from records: RecordBag, _ p: Plan.Planner) -> [(key: String, value: JSONValue?)] {
        var out: [(String, JSONValue?)] = []
        let after = p.stored
        for k in after.keys.sorted() {
            let v = k.hasPrefix("goals:") ? stayFitBack(after[k]!) : after[k]!
            if let old = records[k], value(old) == v { continue }
            if let old = records[k], BackupFile.rawString(old) != nil, case .str(let s) = v {
                out.append((k, .object(JSONObject([("__raw", .string(s))])))); continue
            }
            out.append((k, json(v)))
        }
        for k in records.keys where after[k] == nil { out.append((k, nil)) }
        return out
    }
}

import Foundation
import Engine
import StoreCore

/* LOW CHARGE MORNINGS: one local notification, only on a morning when Charge is in the Low band,
   saying why in a few words, what the app did to today's session, and the one thing that helps
   most. Built from the same drivers, session lines and bedtime Recover shows. Once a day at most,
   in the morning (4:00 to noon), once last night's sleep is in and before a session is logged;
   on by default, off with settings:lowChargeMornings = "0" (Settings › Phone and watch › Notifications). */
public enum LowChargeMorning {
    public static let key = "settings:lowChargeMornings"
    /// The notification's id (one pending at a time).
    public static let id = "lowCharge"
    public static let firstHour = 4, lastHour = 12

    public static func isOn(_ records: RecordBag) -> Bool {
        if SampleData.isOn(records) { return false }      // never from sample data
        if !Sections.recoverOn(records) { return false }  // no Charge without Recover
        guard let v = records[key], v != .null else { return true }
        return v.lenientBool ?? true
    }

    /// Whether to send it now. `lastSent`: the day it last went (device state).
    public static func due(charge: Double?, early: Bool, sessionDone: Bool, sleptLastNight: Bool, hour: Int,
                           today: String, lastSent: String?, on: Bool) -> Bool {
        guard on, lastSent != today, hour >= firstHour, hour < lastHour, sleptLastNight, !sessionDone, !early,
              let c = charge, Band.of(c, early: false, target: false)?.k == "low" else { return false }
        return true
    }

    /// The score gate's reason as the app shows it. The engine's radar reason (pinned by the
    /// spec) speaks of illness; on screen it is strain, with no diagnosis implied.
    public static func gateWords(_ reason: String) -> String {
        reason.hasPrefix("Something is disturbing your physiology")
            ? "Resting heart rate, breathing rate or temperature is well off your normal: your body is under strain. Drinking or travel can do this. Keep today easy. This is not a diagnosis."
            : reason
    }

    /// Why, in a few words: the inputs costing a point or more, a load one said as "after".
    static let reasonWords: [String: String] = [
        "sleep": "short night", "sleepDebt": "short nights adding up", "bedtime": "late night", "regularity": "wake time all over",
        "fitFatigue": "a heavy week", "form": "sessions below your trend", "localFatigue": "muscles still recovering",
        "activity": "a busy day on your feet", "rhrTrend": "resting heart rate up", "rhrAcute": "high resting heart rate",
        "hrvTrend": "HRV below normal", "hrvAcute": "low HRV", "illnessCh": "body under strain", "circadian": "training soon after waking",
        "unwell": "you said you feel unwell", "strain": "body under strain", "injury": "an injury",
        "nadir": "heart rate settling late", "jetLag": "jet lag", "hydration": "low morning weight"]
    static let load: Set<String> = ["fitFatigue", "form", "localFatigue", "activity"]

    /// The one thing that helps most, for the input costing most.
    static func helps(_ k: String?, bed: String?) -> String {
        let night = bed.map { "An early night tonight helps most: lights out by \($0)." } ?? "An early night tonight helps most."
        switch k {
        case "regularity": return "Getting up at the same time tomorrow helps most."
        case "fitFatigue", "form": return "An easy day helps most."
        case "localFatigue": return "Mobility instead of load helps most."
        case "rhrTrend", "rhrAcute", "hrvTrend", "hrvAcute", "nadir": return "A few minutes of slow breathing before bed helps most."
        case "illnessCh", "unwell", "strain", "injury": return "An easy day and rest help most."
        case "activity": return "Keeping today\u{2019}s walking easy helps most."
        case "circadian": return "Training later in the day helps most."
        case "jetLag": return "Morning daylight helps most."
        case "hydration": return "Water before you train helps most."
        default: return night
        }
    }

    /// "Charge 31 · Low" and "Short night after a heavy week. Today's session is lighter:
    /// weights down 5%. An early night tonight helps most."
    public static func text(charge: Double, drivers: [ChargeWhy.Driver], session: RecoverScreen.Session?, bed: String?) -> (title: String, body: String) {
        let title = "Charge \(JS.str(JS.round(charge))) \u{00B7} Low"
        let down = drivers.filter { $0.pts <= -1 && reasonWords[$0.k] != nil }.sorted { $0.pts < $1.pts }
        var parts: [String] = []
        if let a = down.first {
            var r = reasonWords[a.k]!
            if down.count > 1 {
                let b = down[1]
                let w = reasonWords[b.k]!
                r += (!load.contains(a.k) && load.contains(b.k) ? " after " : " and ") + (["sleep", "bedtime"].contains(b.k) ? "a " + w : w)
            }
            parts.append(r.prefix(1).uppercased() + r.dropFirst() + ".")
        } else {
            parts.append("Well under your normal.")
        }
        if let s = session { parts.append(sessionLine(s)) }
        parts.append(helps(down.first?.k, bed: bed))
        return (title, parts.joined(separator: " "))
    }

    /// What the app did to today's session, in one sentence.
    static func sessionLine(_ s: RecoverScreen.Session) -> String {
        if s.title == "Rest day" { return "Nothing planned today, which suits it." }
        for l in s.lines {
            if let r = l.range(of: #"Weights down [0-9.]+%"#, options: .regularExpression) {
                return "Today\u{2019}s session is lighter: " + l[r].lowercased() + "."
            }
        }
        if let l = s.lines.first(where: { !$0.hasPrefix("Planned as is") }) {
            let t = l.trimmingCharacters(in: CharacterSet(charactersIn: ". "))
            return "Today\u{2019}s session is changed: " + t.prefix(1).lowercased() + t.dropFirst() + "."
        }
        return "Go by feel today, and stop early if it drags."
    }

    public struct Note: Equatable { public var id: String, title: String, body: String }

    /// The notification for this morning, if one is due: read from Recover's own model.
    public static func note(_ s: RecoverScreen, records: RecordBag, day: AppDay, lastSent: String?) -> Note? {
        let r = s.readings
        let slept = (records.object("entry:\(day.today)")?.number("durationHrs") ?? 0) > 0
        guard due(charge: s.charge, early: r.early, sessionDone: r.sessionDone, sleptLastNight: slept, hour: Int(day.hour),
                  today: day.today, lastSent: lastSent, on: isOn(records)), let c = s.charge else { return nil }
        let t = text(charge: c, drivers: ChargeWhy.driversNow(r), session: s.session, bed: s.plan.bed)
        return Note(id: id, title: t.title, body: t.body)
    }
}

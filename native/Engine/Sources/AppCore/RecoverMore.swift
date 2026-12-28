import Foundation
import Engine
import StoreCore

/* Recover beyond the two chips' figures: what tomorrow's Charge looks like if you sleep your need
   tonight, the one thing that would help most today (from what is pulling today's number down),
   how regular your sleep timing is, how today's session was changed when Charge is low, and the
   body: current injuries and mobility, each a tap from logging or doing something about it. */
extension RecoverScreen {
    /// Where a line on Recover leads.
    public enum Link: String, Equatable {
        /// Recover's own Sleep chip.
        case sleep
        /// Train on a mobility routine (today's planned one, or one picked for today).
        case mobility
        case train
        case water
        case injuryCheck
        case injuryLog
    }

    // MARK: Tomorrow's Charge

    /// "Tomorrow morning": the Charge your nights say a night of your need gives, and the bedtime
    /// for it; honest when there are too few nights or the hours have not clearly moved it.
    public static func tomorrowRow(plan: NightPlan, hm: (Double) -> String) -> Row {
        let bed = plan.bed.map { ", bed by \($0)" } ?? ""
        if let p = plan.pred, plan.predSure {
            return Row(key: "tomorrow", icon: "moon", title: "Charge tomorrow", sub: "If you sleep \(hm(plan.need))" + bed, value: "~\(JS.str(p))")
        }
        if plan.nights < 7 {
            return Row(key: "tomorrow", icon: "moon", title: "Charge tomorrow", sub: "Fills in after a week \u{00B7} \(min(plan.nights, 7)) of 7", value: "")
        }
        return Row(key: "tomorrow", icon: "moon", title: "Charge tomorrow", sub: "Not enough nights to say yet", value: "")
    }

    // MARK: What would help

    public struct Help: Equatable {
        /// "An earlier night".
        public var title: String
        /// One or two short sentences: why, and what to do.
        public var text: String
        /// The button and where it goes; nil for advice with nothing to open.
        public var button: String?
        public var link: Link?
        /// The input it answers (ChargeWhy's key), and its points today.
        public var driver: String
        public var pts: Double
    }

    /// The input pulling today's number down most (by at least a point), and the one thing to do.
    public static func help(drivers: [ChargeWhy.Driver], plan: NightPlan, sessionDone: Bool) -> Help? {
        guard let d = drivers.first(where: { $0.pts <= -1 }) else { return nil }
        let bed = plan.bed.map { "Bed by \($0) tonight." } ?? "In bed at your usual time tonight."
        let wake = plan.wake.map { "Up within half an hour of \($0) tomorrow, weekend too." } ?? "Up at the same time tomorrow, weekend too."
        func h(_ t: String, _ x: String, _ b: String? = nil, _ l: Link? = nil) -> Help { Help(title: t, text: x, button: b, link: l, driver: d.k, pts: d.pts) }
        let breathe = "A few minutes of slow breathing before bed helps you settle."
        let train = sessionDone ? nil : "Open Train"
        switch d.k {
        case "unwell": return h("Rest today", "You said you feel unwell. Rest, or keep it very easy.", train, train == nil ? nil : .train)
        case "strain": return h("Take it easy", "Your heart rate, breathing or temperature is off your normal. Rest is the fast way back.", train, train == nil ? nil : .train)
        case "injury": return h("Mind the injury", "Work round it today. A mobility routine keeps the rest moving.", "Mobility", .mobility)
        case "sleep": return h("An earlier night", "Last night was short. " + bed, "Sleep", .sleep)
        case "sleepDebt": return h("Pay back sleep", "Short nights are adding up. 30 to 45 minutes extra a night for four nights pays most of it back.", "Sleep", .sleep)
        case "bedtime": return h("Your usual bedtime", "You went to bed late. " + bed, "Sleep", .sleep)
        case "regularity": return h("Same wake time", "Your wake time is moving around. " + wake, "Sleep", .sleep)
        case "fitFatigue": return h("An easy day", "Training is heavier than you have adapted to. Keep today light.", train, train == nil ? nil : .train)
        case "form": return h("An easy week", "Recent sessions came in under your trend. Ease off for a few days.", train, train == nil ? nil : .train)
        case "localFatigue": return h("Mobility, not load", "The muscles today uses are still recovering. A mobility routine instead, or train something else.", "Mobility", .mobility)
        case "rhrAcute": return h("A breathing session", "Resting heart rate was high last night. " + breathe)
        case "rhrTrend": return h("A breathing session", "Resting heart rate is above your normal. " + breathe)
        case "hrvAcute": return h("A breathing session", "HRV was low last night. " + breathe)
        case "hrvTrend": return h("A breathing session", "HRV is under your normal. " + breathe)
        case "nadir": return h("A breathing session", "Your heart rate settled late in the night. " + breathe)
        case "illnessCh": return h("Rest today", "Breathing rate or skin temperature is above your normal. Rest is the fast way back.", train, train == nil ? nil : .train)
        case "activity": return h("Keep walking easy", "Yesterday was much busier on your feet than usual.")
        case "circadian": return h("Train later", "Sessions soon after waking read lower. A few hours later helps.", train, train == nil ? nil : .train)
        case "jetLag": return h("Morning light", "Your body clock is catching up. Daylight early and a normal bedtime.")
        case "hydration": return h("Drink first", "This morning\u{2019}s weight is under your trend. Water before you train.", "Add water", .water)
        default: return nil
        }
    }

    // MARK: Sleep timing

    /// The last fourteen nights' bed and wake times: the usual of each and how far nights stray
    /// from it (the mean distance from the median, minutes). Bedtimes before noon count as after
    /// midnight.
    public struct Timing: Equatable {
        public var bed: String, wake: String
        public var bedSpread: Double, wakeSpread: Double
        public var nights: Int
        /// Last night's bedtime against the usual, minutes (later is positive).
        public var lastBedOff: Double?
        public var word: String {
            let s = max(bedSpread, wakeSpread)
            return s <= 30 ? "Steady" : s <= 60 ? "Varies" : "Irregular"
        }
    }
    public static let timingMinNights = 5

    static func clockMin(_ v: JSONValue?) -> Double? {
        guard let s = v?.string, s.range(of: #"^\d{1,2}:\d{2}"#, options: .regularExpression) != nil else { return nil }
        let p = s.split(separator: ":").map { Double($0.prefix(2)) ?? 0 }
        guard p[0] < 24, p[1] < 60 else { return nil }
        return p[0] * 60 + p[1]
    }
    static func clock(_ m: Double) -> String {
        let r = Whole.int(JS.round(m / 5) * 5), x = ((r % 1440) + 1440) % 1440
        return String(format: "%02d:%02d", x / 60, x % 60)
    }

    /// When you fell asleep: Health's or your own time, else the wake time less the hours. Not from a guess.
    static func bedTime(_ e: JSONObject, wake: Double) -> Double? {
        if let b = clockMin(e["bedClock"]) { return b }
        guard e.bool("sleepEst") != true, let h = e.number("durationHrs"), h > 1, h < 16 else { return nil }
        return (wake - h * 60 + 1440).truncatingRemainder(dividingBy: 1440)
    }

    public static func timing(_ records: RecordBag, day: AppDay) -> Timing? {
        var beds: [Double] = [], wakes: [Double] = [], last: Double? = nil
        for i in 0..<14 {
            let d = Day.shift(day.today, -i)
            guard let e = records.object("entry:\(d)"), let w = clockMin(e["wakeClock"]), let b = bedTime(e, wake: w) else { continue }
            let bn = b < 720 ? b + 1440 : b
            if i == 0 { last = bn }
            beds.append(bn); wakes.append(w)
        }
        guard beds.count >= timingMinNights, let mb = JS.median(beds), let mw = JS.median(wakes) else { return nil }
        func spread(_ xs: [Double], _ m: Double) -> Double { JS.round(xs.reduce(0) { $0 + abs($1 - m) } / Double(xs.count)) }
        return Timing(bed: clock(mb), wake: clock(mw), bedSpread: spread(beds, mb), wakeSpread: spread(wakes, mw), nights: beds.count, lastBedOff: last.map { $0 - mb })
    }

    /// `nights`: nights with bed and wake times in the last fourteen (counted while it waits).
    public static func timingRow(_ t: Timing?, nights: Int = 0) -> Row {
        guard let t else { return Row(key: "timing", icon: "moon", title: "Sleep timing", sub: timingWait(nights: nights), value: "") }
        var sub = "Bed ~\(t.bed), up ~\(t.wake), \u{00B1}\(JS.str(JS.round(max(t.bedSpread, t.wakeSpread)))) min"
        if let o = t.lastBedOff, abs(o) >= 45 { sub = "Last night \(JS.str(JS.round(abs(o) / 5) * 5)) min \(o > 0 ? "late" : "early") \u{00B7} usual \(t.bed)" }
        return Row(key: "timing", icon: "moon", title: "Sleep timing", sub: sub, value: t.word)
    }

    // MARK: Today's session, as Charge changed it

    public struct Session: Equatable {
        /// "Lower body", "Lower body + Easy run", or "Rest day".
        public var title: String
        /// What changed: "Trimmed: Charge low", "-1 rep", "Weights down 3% for today's Charge".
        public var lines: [String]
    }

    /// Shown when Charge is low or below normal, or when the app changed today's session anyway;
    /// nothing once a session is done today.
    public static func session(records: RecordBag, day: AppDay, charge: Double?, band: Band.Mark?, learned: Readiness.Learned?, sessionDone: Bool) -> Session? {
        guard !sessionDone else { return nil }
        let today = day.today
        let blocks = ["am", "pm"].compactMap { records.object("weekplan:\(today):\($0)") }
        guard loggedToday(records, today, types: ["strength", "run"]) == false else { return nil }
        var lines: [String] = []
        if let applied = records.object("autoAdjust:\(today)")?.object("applied") {
            for m in applied {
                let l = Words.stored((m.value["line"]?.string ?? "").trimmingCharacters(in: .whitespaces))
                if !l.isEmpty { lines.append(l) }
            }
        }
        if let l = TrainMore.leverText(records, today: today) { lines.append(l + ", accepted today") }
        let low = ["low", "below"].contains(band?.k ?? "")
        guard low || !lines.isEmpty else { return nil }
        if blocks.isEmpty {
            return Session(title: "Rest day", lines: lines.isEmpty ? ["Nothing planned. That suits a low Charge."] : lines)
        }
        if blocks.contains(where: { $0.string("type") == "strength" }), let a = TrainMore.chargeAdjust("lift", charge: charge, learned: learned), !a.flat {
            let pct = JS.round(abs(a.adj) * 1000) / 10
            if pct >= 1 { lines.append("Weights \(a.adj > 0 ? "up" : "down") \(JS.str(pct))% for today\u{2019}s Charge") }
        }
        if lines.isEmpty { lines.append("Planned as is. Go by feel, and stop early if it drags.") }
        return Session(title: blocks.map(PlannedWeek.title).joined(separator: " + "), lines: lines)
    }

    static func loggedToday(_ records: RecordBag, _ today: String, types: Set<String>) -> Bool {
        records.keys(prefix: "training:\(today)").contains { k in
            guard let o = records.object(k), o.string("date") == today else { return false }
            return types.contains(o.string("type") ?? "")
        }
    }

    // MARK: Body

    public struct BodyRow: Equatable {
        public var key: String, title: String, sub: String, value: String
        public var link: Link
    }

    /// Current injuries (unresolved), worst first, each with how bad it is now; then a row to log
    /// one; then mobility as recovery work only (no skill levels here: those live on Plan): today's
    /// planned routine, or one suggested for an injured area or muscles still recovering.
    public static func body(records: RecordBag, day: AppDay, muscleFatigue: Bool) -> [BodyRow] {
        var out: [BodyRow] = []
        var hurt: [(o: JSONObject, sev: Double)] = []
        for k in records.keys(prefix: "injury:") {
            guard let o = records.object(k), o.bool("resolved") != true, o.string("status") != "resolved",
                  let r = records.decode(k, as: InjuryRecord.self), r.initialSeverity.isFinite else { continue }
            hurt.append((o, r.severityNow(today: day.today, nowMs: day.nowMs, timeZone: day.timeZone)))
        }
        hurt.sort { $0.sev > $1.sev }
        for (o, sev) in hurt.prefix(3) {
            let raw = (o.string("part") ?? "").trimmingCharacters(in: .whitespaces)
            let part = raw.isEmpty ? "Injury" : raw.prefix(1).uppercased() + raw.dropFirst()
            // The rating you last gave and when, as the Train card and the check itself say it (the
            // decayed estimate only orders the rows).
            let rated = (o.string("confirmedOn") ?? o.string("date")).map { Day.between($0, day.today) } ?? 0
            let sub = rated <= 0 ? "Rated today" : "Rated " + (rated == 1 ? "yesterday" : "\(rated) days ago") + " \u{00B7} tap to check"
            let last = Whole.int(JS.round(o.number("initialSeverity") ?? sev))
            out.append(BodyRow(key: "injury:\(o.string("id") ?? part)", title: part, sub: sub, value: "\(last)/10", link: .injuryCheck))
        }
        if hurt.count > 3 { out[out.count - 1].sub += " \u{00B7} \(hurt.count - 3) more" }
        out.append(hurt.isEmpty
            ? BodyRow(key: "injurylog", title: "Injuries", sub: "None. Log an injury and the plan works round it", value: "", link: .injuryLog)
            : BodyRow(key: "injurylog", title: "Log an injury", sub: "", value: "", link: .injuryLog))
        if let b = ["am", "pm"].compactMap({ records.object("weekplan:\(day.today):\($0)") }).first(where: { $0.string("type") == "mobility" }) {
            let done = loggedToday(records, day.today, types: ["mobility"])
            out.append(BodyRow(key: "mobility", title: PlannedWeek.title(b), sub: done ? "Done today" : "Planned today", value: "", link: .mobility))
        } else if let worst = hurt.first, worst.sev >= 1 {
            let part = (worst.o.string("part") ?? "").lowercased().trimmingCharacters(in: .whitespaces)
            out.append(BodyRow(key: "mobility", title: "Mobility routine", sub: part.isEmpty ? "Gentle movement, if it doesn\u{2019}t hurt" : "Gentle range of motion for the \(part)", value: "", link: .mobility))
        } else if muscleFatigue {
            out.append(BodyRow(key: "mobility", title: "Mobility routine", sub: "Muscles still recovering: move them, don\u{2019}t load them", value: "", link: .mobility))
        }
        return out
    }
}

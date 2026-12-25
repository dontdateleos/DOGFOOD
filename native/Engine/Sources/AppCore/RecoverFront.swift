import Foundation
import Engine
import StoreCore

/* RECOVER'S FRONT: one page in place of the Charge and Sleep chips. Charge on the band with what
   took most of it as three bars; Sleep as a lit card with its score; Tonight, Heart and Tomorrow
   as small cards that open in place. The words here, the drawing in RecoverView. */
extension RecoverScreen {
    public struct WhyBar: Equatable {
        public var label: String, pts: String
        /// The bar's length against the longest, 0 to 1.
        public var share: Double
    }

    /// What took most from Charge, for the band: the two biggest and the rest as one. From the
    /// reasons you woke below your middle; else from what the day has spent since.
    public static func whyBars(_ why: ChargeWhy) -> [WhyBar] {
        var took: [(label: String, pts: Double)] = why.down.map { ($0.label, abs(JS.round($0.pts))) }
        if took.isEmpty {
            took = why.rows.dropFirst().compactMap { r in
                guard r.value.hasPrefix("\u{2212}"), let n = Double(r.value.dropFirst()) else { return nil }
                return (r.label.components(separatedBy: " \u{00B7} ").first ?? r.label, n)
            }
        }
        took = took.filter { $0.pts > 0 }
        guard !took.isEmpty else { return [] }
        let named = took.filter { $0.label != "Everything else" }.sorted { $0.pts > $1.pts }
        var out = Array(named.prefix(2))
        let rest = took.reduce(0) { $0 + $1.pts } - out.reduce(0) { $0 + $1.pts }
        if rest > 0 { out.append(("The rest", rest)) }
        let top = out.map(\.pts).max() ?? 1
        return out.map { WhyBar(label: $0.label, pts: "\u{2212}" + JS.str($0.pts), share: $0.pts / top) }
    }

    public struct SleepCard: Equatable {
        /// The score, or the hours while there is no score yet.
        public var score: String
        /// "7 h · 45 min short".
        public var note: String
        public var spoken: String
    }

    /// Last night for the lit card; nil when it is not logged.
    public var sleepCard: SleepCard? {
        guard last > 0 else { return nil }
        let short = JS.round((plan.need - last) * 60 / 5) * 5
        let by = short >= 60 ? hm(short / 60) : "\(JS.str(short)) min"
        let note = hm(last) + (short >= 15 ? " \u{00B7} \(by) short" : "") + (estimated ? " \u{00B7} estimated" : "")
        let score = pillars.sleep.map(JS.str)
        return SleepCard(score: score ?? hm(last), note: score == nil ? (estimated ? "Estimated" : "") : note,
                         spoken: "Sleep" + (score.map { ", score \($0)" } ?? "") + ", " + note)
    }

    public struct Small: Equatable { public var key: String, label: String, figure: String, of: String, spoken: String }

    /// Tonight's bedtime, resting heart rate and tomorrow's Charge: a dash where one is not known yet.
    public var smalls: [Small] {
        let t = Self.tomorrowRow(plan: plan, hm: hm)
        let bed = flight?.tonightBed ?? plan.bed
        return [
            Small(key: "tonight", label: "Tonight", figure: bed ?? "\u{2013}", of: "Bed by", spoken: bed.map { "Tonight, bed by \($0)" } ?? "Tonight, no bedtime yet"),
            Small(key: "heart", label: "Heart", figure: rhr.map(JS.str) ?? "\u{2013}", of: "bpm, resting", spoken: rhr.map { "Resting heart rate \(JS.str($0))" } ?? "Resting heart rate, not known yet"),
            Small(key: "tomorrow", label: "Tomorrow", figure: (t.value ?? "").isEmpty ? "\u{2013}" : (t.value ?? ""), of: "Charge", spoken: "Charge tomorrow, " + ((t.value ?? "").isEmpty ? t.sub : (t.value ?? "").replacingOccurrences(of: "~", with: "about ")))]
    }

    public struct Opened: Equatable {
        public var label: String, headline: String
        public var lines: [String]
        public var button: String?
    }

    /// One of the small cards opened in place.
    public func opened(_ key: String) -> Opened {
        switch key {
        case "heart":
            let row = rows(.charge).first { $0.key == "rhr" }
            return Opened(label: "Resting heart rate", headline: rhr.map { "\(JS.str($0)) bpm" } ?? "Not known yet", lines: [row?.sub ?? ""].filter { !$0.isEmpty },
                          button: rhr != nil ? "See the trend" : nil)
        case "tomorrow":
            let t = Self.tomorrowRow(plan: plan, hm: hm)
            let b = rows(.sleep).first { $0.key == "balance" }
            let bal = b.map { ($0.value ?? "").isEmpty ? $0.sub : "Training and sleep score \($0.value ?? ""). \($0.sub)." }
            return Opened(label: "Charge tomorrow", headline: (t.value ?? "").isEmpty ? "Not yet" : "About \((t.value ?? "").replacingOccurrences(of: "~", with: ""))",
                          lines: [t.sub + ".", bal ?? ""].filter { $0.count > 1 }, button: nil)
        default:
            let bed = flight?.tonightBed ?? plan.bed
            let timing = Self.timingRow(self.timing, nights: self.timing == nil ? Self.timedNights(records, day) : 0)
            let settled = Pillars.sleepNeedWords(records).learning.isEmpty
            return Opened(label: "Tonight", headline: bed.map { "Bed by \($0)" } ?? "No bedtime yet",
                          lines: ["For \(hm(plan.need)), your sleep need" + (settled ? "." : ", still being learned."), timing.sub + "."],
                          button: bed != nil && !SampleData.isOn(records) ? "Remind me" : nil)
        }
    }

    /// Tonight's bedtime dragged earlier or later by `by` minutes: the time, and the sleep it leaves
    /// before the usual wake ("7 h 40 of sleep before 06:30"), when the wake time is known.
    public static func bedMoved(_ bed: String, by: Int, wake: String?) -> (bed: String, line: String?) {
        func mins(_ t: String) -> Int? {
            let p = t.split(separator: ":").compactMap { Int($0) }
            return p.count == 2 ? p[0] * 60 + p[1] : nil
        }
        guard let b = mins(bed) else { return (bed, nil) }
        let m = ((b + by) % 1440 + 1440) % 1440
        let out = String(format: "%02d:%02d", m / 60, m % 60)
        guard let w = wake.flatMap(mins) else { return (out, nil) }
        let span = ((w - m) % 1440 + 1440) % 1440
        return (out, "\(span / 60) h" + (span % 60 > 0 ? " \(span % 60)" : "") + " in bed before \(wake ?? "")")
    }

    /// The week in a sentence, for the lit card over the bars.
    public var weekSay: (title: String, line: String) {
        let ch = weekHero(.charge), sl = weekHero(.sleep)
        let short = recap(.sleep)?.rows.first?.value ?? ""
        let n = Int(short.components(separatedBy: " ").first ?? "") ?? 0
        let title = ch.figure == "\u{2013}" ? "Nothing to go on yet" : n >= 3 ? "Short nights are adding up"
            // Low most of the week (under 31, as the morning note counts it) is not a rested one, however the nights went.
            : (Double(ch.figure) ?? 100) < 31 ? "Charge ran low" : n > 0 ? "Mostly rested" : "A rested week"
        let line = [ch.figure == "\u{2013}" ? ch.line : "Charge averaged \(ch.figure).", sl.figure == "\u{2013}" ? "" : "Sleep averaged \(sl.figure), \(short) nights short."]
            .filter { !$0.isEmpty }.joined(separator: " ")
        return (title, line)
    }
}

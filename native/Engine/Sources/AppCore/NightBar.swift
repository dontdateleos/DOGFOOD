import Foundation
import Engine
import StoreCore

/* LAST NIGHT AS ONE BAR (Recover's Sleep): asleep to woke along a time axis, the times awake cut
   out of it when Apple Health gave them (entry.sleepGaps, from HealthMerge.gaps), else one solid
   bar; your usual bed and wake times are marked on the same axis (the medians of Sleep timing). */
extension RecoverScreen {
    public struct NightBar: Equatable {
        public struct Gap: Equatable { public var from: Double, to: Double }
        /// "22:55" and "06:27".
        public var asleep: String, woke: String
        /// Where the night sits on the axis, 0 to 1 (the axis also holds the usual times).
        public var from: Double, to: Double
        /// The times awake, as shares of the axis.
        public var gaps: [Gap]
        /// The night by stage, when Apple Health told them apart (entry.sleepStages): where each
        /// stretch sits on the axis and how deep it was (1 light, 2 REM, 3 deep).
        public struct Stage: Equatable { public var from: Double, to: Double, depth: Int }
        public var stages: [Stage] = []
        /// "Deep 1 h 20 \u{00B7} REM 1 h 45", with the stages.
        public var stagesNote: String? = nil
        /// "Awake 12 min", when known.
        public var note: String?
        /// Your usual bed and wake times on the axis, and in words ("Usual 22:50 to 06:30").
        public var usualBed: Double?, usualWake: Double?
        public var usual: String?
        public var spoken: String
    }

    /// Nil when last night has no wake time, or is only a guess.
    public var nightBar: NightBar? { Self.nightBar(night, timing: timing) }

    static func nightBar(_ e: JSONObject?, timing: Timing?) -> NightBar? {
        guard let e, let w = clockMin(e["wakeClock"]), let b0 = bedTime(e, wake: w), let h = e.number("durationHrs"), h > 0 else { return nil }
        // Minutes from the wake day's midnight: the evening before is negative.
        let b = b0 >= w ? b0 - 1440 : b0
        guard w - b >= 30 else { return nil }
        func near(_ clock: String?, _ x: Double) -> Double? {
            guard let m = clockMin(clock.map { .string($0) }) else { return nil }
            return [m - 1440, m, m + 1440].min { abs($0 - x) < abs($1 - x) }
        }
        // The usual times count when they are within three hours of the night's own.
        let ub = near(timing?.bed, b).flatMap { abs($0 - b) <= 180 ? $0 : nil }, uw = near(timing?.wake, w).flatMap { abs($0 - w) <= 180 ? $0 : nil }
        let lo = min(b, ub ?? b), hi = max(w, uw ?? w), span = hi - lo
        func at(_ m: Double) -> Double { (m - lo) / span }
        var gaps: [NightBar.Gap] = []
        for g in e.objects("sleepGaps") ?? [] {
            guard let a = g.number("at"), let m = g.number("min"), a >= 0, m > 0, b + a + m <= w else { continue }
            gaps.append(.init(from: at(b + a), to: at(b + a + m)))
        }
        let awake = e.number("awakeMin").flatMap { $0 >= 1 ? $0 : nil } ?? (gaps.isEmpty ? nil : JS.round((e.objects("sleepGaps") ?? []).reduce(0) { $0 + ($1.number("min") ?? 0) }))
        let note = awake.map { "Awake \(JS.str(JS.round($0))) min" }
        func clk(_ m: Double) -> String { let x = ((Whole.int(m) % 1440) + 1440) % 1440; return String(format: "%02d:%02d", x / 60, x % 60) }
        let usual = timing.flatMap { t in ub != nil || uw != nil ? "Usual \(t.bed) to \(t.wake)" : nil }
        let spoken = "Last night. Asleep \(clk(b)), woke \(clk(w))." + (note.map { " \($0)." } ?? "") + (usual.map { " \($0)." } ?? "")
        var stages: [NightBar.Stage] = []
        var deep = 0.0, rem = 0.0
        for g in e.objects("sleepStages") ?? [] {
            guard let a = g.number("at"), let m = g.number("min"), let k = g.number("s"), a >= 0, m > 0, b + a + m <= w + 1 else { continue }
            let depth = k == 4 ? 3 : k == 5 ? 2 : 1
            if depth == 3 { deep += m } else if depth == 2 { rem += m }
            stages.append(.init(from: at(b + a), to: min(1, at(b + a + m)), depth: depth))
        }
        func hm(_ m: Double) -> String { let x = Whole.int(JS.round(m)); return x >= 60 ? "\(x / 60) h" + (x % 60 > 0 ? String(format: " %02d", x % 60) : "") : "\(x) min" }
        let stagesNote = stages.isEmpty || (deep == 0 && rem == 0) ? nil : [deep > 0 ? "Deep " + hm(deep) : nil, rem > 0 ? "REM " + hm(rem) : nil].compactMap { $0 }.joined(separator: " \u{00B7} ")
        var bar = NightBar(asleep: clk(b), woke: clk(w), from: at(b), to: at(w), gaps: gaps.sorted { $0.from < $1.from }, note: note,
                           usualBed: ub.map(at), usualWake: uw.map(at), usual: usual, spoken: spoken + (stagesNote.map { " \($0)." } ?? ""))
        bar.stages = stages.sorted { $0.from < $1.from }; bar.stagesNote = stagesNote
        return bar
    }
}

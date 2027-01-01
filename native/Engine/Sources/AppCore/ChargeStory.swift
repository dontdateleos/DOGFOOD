import Foundation
import Engine
import StoreCore

/* CHARGE AS A SENTENCE: what took from today's number and what put some back, in plain words, then the same
   as one bar split by share. Built from See why's own parts (ChargeWhy), in whole points that always add up:
   50 (your own middle), less what took, plus what gave, is the number on the page. Whatever is not named, or
   is too small for its name to fit under its piece, is "Other". */
public struct ChargeStory: Equatable {
    public struct Part: Equatable, Sendable {
        public var key: String
        /// "a heavy week", as it stands in the sentence; "Training", under its piece of the bar.
        public var phrase: String, short: String
        public var pts: Int
    }
    /// A stretch of the sentence: the numbers are bold.
    public struct Run: Equatable, Sendable { public var text: String, bold: Bool }
    /// One piece of the bar.
    public struct Piece: Equatable, Sendable {
        public var part: Part
        /// "Training 17".
        public var label: String { "\(part.short) \(part.pts)" }
    }

    /// The number on the page; nil with no reading yet.
    public let value: Int?
    /// Biggest first, "Other" last.
    public let took: [Part], gave: [Part]
    /// Said in place of the sentence while there is no number.
    let wait: String

    public init(value: Double?, took: [(key: String, pts: Double)], gave: [(key: String, pts: Double)], wait: String = "Charge fills in each morning.") {
        self.wait = wait
        guard let v = value, v.isFinite else { self.value = nil; self.took = []; self.gave = []; return }
        let n = Whole.int(JS.round(max(0, min(100, v))))
        self.value = n
        var t = Self.gather(took, Self.downWords), g = Self.gather(gave, Self.upWords)
        // What is missing so that 50, less what took, plus what gave, is the number.
        let off = (50 - n) - (Self.sum(t) - Self.sum(g))
        if off > 0 {
            // At the very top, more was given than there was room for.
            if n == 100 { g = Self.shrink(g, by: off); t[Self.other, default: 0] += (50 - n) - (Self.sum(t) - Self.sum(g)) } else { t[Self.other, default: 0] += off }
        } else if off < 0 {
            // At nothing left, the day asked for more than there was.
            if n == 0 { t = Self.shrink(t, by: -off); g[Self.other, default: 0] += (Self.sum(t) - Self.sum(g)) - (50 - n) } else { g[Self.other, default: 0] += -off }
        }
        // Unnamed points on both sides say nothing: only what is left between them counts.
        let both = min(t[Self.other] ?? 0, g[Self.other] ?? 0)
        if both > 0 { t[Self.other]! -= both; g[Self.other]! -= both }
        self.took = Self.parts(t, down: true); self.gave = Self.parts(g, down: false)
    }

    /// Today's, from See why's parts.
    public init(_ w: ChargeWhy, wait: String = "Charge fills in each morning.") {
        self.init(value: w.value, took: w.down.map { ($0.k, -$0.pts) } + w.today.filter { $0.pts < 0 }.map { ($0.k, -$0.pts) },
                  gave: w.up.map { ($0.k, $0.pts) } + w.today.filter { $0.pts > 0 }.map { ($0.k, $0.pts) }, wait: wait)
    }

    // MARK: the sentence

    /// More was put in than was taken: the sentence and the bar start with that.
    public var risen: Bool { Self.sum(gave) > Self.sum(took) }
    /// The side the bar shows.
    var lead: [Part] { risen ? gave : took }

    public var runs: [Run] {
        guard value != nil else { return [Run(text: wait, bold: false)] }
        let first = pieces.map(\.part), named = first.filter { $0.key != Self.other }, rest = first.first { $0.key == Self.other }
        let back = Self.named(risen ? took : gave)
        // A point or two with no name is rounding, not news.
        guard !named.isEmpty || (rest?.pts ?? 0) > 2 else {
            return back.isEmpty ? [Run(text: "Nothing has moved Charge much today.", bold: false)] : Self.say(back, verb: risen ? "took" : "put back") + [Run(text: ".", bold: false)]
        }
        var list = named
        if let r = rest, r.pts > max(2, named.last?.pts ?? 0) { list.append(r) }
        var out = Self.say(list, verb: risen ? "added" : "took")
        if back.isEmpty {
            out.append(Run(text: risen ? ". Nothing has taken from it yet." : ". Nothing has put it back yet.", bold: false))
        } else {
            out.append(Run(text: ". ", bold: false))
            out += Self.say(back, verb: risen ? "took" : "put back")
            out.append(Run(text: ".", bold: false))
        }
        return out
    }
    public var sentence: String { runs.map(\.text).joined() }

    /// The two biggest with a name, or the unnamed ones when they are all there is.
    private static func named(_ all: [Part]) -> [Part] {
        let n = all.filter { $0.key != other }
        return n.isEmpty ? all.filter { $0.pts > 2 } : Array(n.prefix(2))
    }
    /// "A heavy week took 17, sore muscles 9, and weaker sessions 8", with no stop.
    private static func say(_ ps: [Part], verb: String) -> [Run] {
        var out: [Run] = []
        for (i, p) in ps.enumerated() {
            let join = i == 0 ? "" : ps.count == 2 ? " and " : i == ps.count - 1 ? ", and " : ", "
            let words = i == 0 ? p.phrase.prefix(1).uppercased() + p.phrase.dropFirst() + " " + verb : p.phrase
            out.append(Run(text: join + words + " ", bold: false))
            out.append(Run(text: String(p.pts), bold: true))
        }
        return out
    }

    // MARK: the bar

    /// The narrowest the bar is drawn, and the space between its pieces.
    static let narrow = 320.0
    public static let gap = 4.0
    /// Room for a name and its number, at 12 pt.
    static func room(_ p: Piece) -> Double { Double(p.label.count) * 6.3 + 4 }

    /// At most three with a name, each wide enough for it, then Other. Nothing when all there is is rounding.
    public var pieces: [Piece] {
        let all = lead, total = Self.sum(all)
        let named = all.filter { $0.key != Self.other }
        guard total > 2 || !named.isEmpty else { return [] }
        for k in stride(from: min(3, named.count), through: 1, by: -1) {
            let out = Self.cut(named, k, total: total)
            if k == 1 || Self.fits(out, total: total) { return out }
        }
        return Self.cut(named, 0, total: total)
    }
    private static func cut(_ named: [Part], _ k: Int, total: Int) -> [Piece] {
        let keep = Array(named.prefix(k)), rest = total - sum(keep)
        guard rest > 0 else { return keep.map { Piece(part: $0) } }
        // One part on its own keeps its name.
        if named.count == k + 1, named[k].pts == rest { return (keep + [named[k]]).map { Piece(part: $0) } }
        return (keep + [Part(key: other, phrase: otherPhrase, short: "Other", pts: rest)]).map { Piece(part: $0) }
    }
    /// A name may widen its own piece a little, never make a small one look large; the last may, being the rest.
    private static func fits(_ ps: [Piece], total: Int) -> Bool {
        let w = narrow - gap * Double(ps.count - 1)
        guard ps.reduce(0, { $0 + room($1) }) <= w else { return false }
        return ps.dropLast().allSatisfy { room($0) <= 1.5 * w * Double($0.part.pts) / Double(total) }
    }
    /// How wide each piece is in a bar this wide: by its share, and never narrower than its name.
    public func widths(_ width: Double) -> [Double] {
        let ps = pieces, w = max(0, width - Self.gap * Double(max(0, ps.count - 1)))
        guard !ps.isEmpty else { return [] }
        let needs = ps.map(Self.room)
        guard needs.reduce(0, +) <= w else { let k = w / needs.reduce(0, +); return needs.map { $0 * k } }
        var held = Set<Int>()
        while true {
            let left = w - held.reduce(0) { $0 + needs[$1] }
            let pts = Double(ps.indices.filter { !held.contains($0) }.reduce(0) { $0 + ps[$1].part.pts })
            func share(_ i: Int) -> Double { pts > 0 ? left * Double(ps[i].part.pts) / pts : 0 }
            let short = ps.indices.filter { !held.contains($0) && share($0) < needs[$0] }
            if short.isEmpty || held.count + short.count == ps.count { return ps.indices.map { held.contains($0) ? needs[$0] : max(needs[$0], share($0)) } }
            held.formUnion(short)
        }
    }
    /// The bar for VoiceOver.
    public var spokenBar: String { (risen ? "What added to it: " : "What took from it: ") + pieces.map(\.label).joined(separator: ", ") }
    /// The biggest named thing on the side the bar shows, for a row that says it in a line.
    public var top: Part? { took.first { $0.key != Self.other } }

    // MARK: words

    static let other = "other", otherPhrase = "other things"
    /// Each part: in the sentence, and under the bar. Keys as ChargeWhy and Charge have them.
    static let downWords: [String: (String, String)] = [
        "form": ("weaker sessions", "Sessions"), "hrvTrend": ("HRV below your normal", "HRV"), "rhrTrend": ("a raised resting heart rate", "Resting HR"),
        "rhrAcute": ("a high heart rate last night", "Heart rate"), "sleep": ("a short night", "Sleep"), "hrvAcute": ("low HRV last night", "HRV"),
        "sleepDebt": ("sleep debt", "Sleep debt"), "regularity": ("changing wake times", "Wake time"), "illnessCh": ("breathing or temperature off your normal", "Breathing"),
        "fitFatigue": ("a heavy week", "Training"), "activity": ("a busy day yesterday", "Yesterday"), "circadian": ("training soon after waking", "Early start"),
        "localFatigue": ("sore muscles", "Sore"), "nadir": ("a heart rate slow to settle", "Settling"), "bedtime": ("a late bedtime", "Bedtime"),
        "jetLag": ("jet lag", "Jet lag"), "hydration": ("a low morning weight", "Weight"),
        "unwell": ("feeling unwell", "Unwell"), "strain": ("a body under strain", "Strain"), "injury": ("an injury", "Injury"),
        "lift": ("today\u{2019}s lifting", "Lifting"), "run": ("today\u{2019}s running", "Running"), "cardio": ("today\u{2019}s cardio", "Cardio"),
        "conditioning": ("today\u{2019}s conditioning", "Conditioning"), "day": ("a busy day on your feet", "Steps"), "long day": ("a long day", "Long day"),
        "low fuel": ("little food today", "Food"), "low water": ("little water today", "Water"), "underfuelled": ("a week of eating too little", "Low food")]
    static let upWords: [String: (String, String)] = [
        "form": ("sessions going well", "Sessions"), "hrvTrend": ("HRV above your normal", "HRV"), "rhrTrend": ("a low resting heart rate", "Resting HR"),
        "rhrAcute": ("a low heart rate last night", "Heart rate"), "sleep": ("a good night", "Sleep"), "hrvAcute": ("good HRV last night", "HRV"),
        "sleepDebt": ("no sleep debt", "Sleep debt"), "regularity": ("steady wake times", "Wake time"), "illnessCh": ("normal breathing and temperature", "Breathing"),
        "fitFatigue": ("a balanced training load", "Training"), "activity": ("a normal day yesterday", "Yesterday"), "circadian": ("a good time to train", "Timing"),
        "localFatigue": ("fresh muscles", "Muscles"), "nadir": ("a heart rate that settled early", "Settling"), "bedtime": ("your usual bedtime", "Bedtime"),
        "jetLag": ("no jet lag", "Jet lag"), "hydration": ("good hydration", "Weight"), "nap": ("a nap", "Nap")]

    private static func parts(_ d: [String: Int], down: Bool) -> [Part] {
        d.filter { $0.value > 0 }.map { k, n in
            let w = k == other ? (otherPhrase, "Other") : (down ? downWords : upWords)[k] ?? (otherPhrase, "Other")
            return Part(key: k, phrase: w.0, short: w.1, pts: n)
        }
        .sorted { a, b in
            if (a.key == other) != (b.key == other) { return b.key == other }
            return a.pts != b.pts ? a.pts > b.pts : a.key < b.key
        }
    }
    /// Whole points by key; the same thing twice (two runs) is one part, and a part with no words here (a new input)
    /// goes with Other, never by its code.
    private static func gather(_ ps: [(key: String, pts: Double)], _ words: [String: (String, String)]) -> [String: Int] {
        var out: [String: Int] = [:]
        for p in ps where p.pts.isFinite && p.pts > 0 {
            out[words[p.key] != nil ? p.key : other, default: 0] += Whole.int(JS.round(p.pts))
        }
        return out.filter { $0.value > 0 }
    }
    private static func sum(_ d: [String: Int]) -> Int { d.values.reduce(0, +) }
    private static func sum(_ ps: [Part]) -> Int { ps.reduce(0) { $0 + $1.pts } }
    /// Takes `by` points off, each part giving by its size, whole points, biggest remainders first.
    private static func shrink(_ d: [String: Int], by: Int) -> [String: Int] {
        let total = sum(d), to = max(0, total - by)
        guard total > 0 else { return d }
        var out: [String: Int] = [:], odd: [(key: String, part: Int)] = []
        for (k, n) in d { out[k] = n * to / total; odd.append((k, n * to % total)) }
        odd.sort { $0.part != $1.part ? $0.part > $1.part : $0.key < $1.key }
        for o in odd.prefix(to - sum(out)) { out[o.key]! += 1 }
        return out.filter { $0.value > 0 }
    }
}

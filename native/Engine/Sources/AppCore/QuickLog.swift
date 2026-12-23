import Foundation
import Engine
import StoreCore

/* Quick log: a workout pasted from Notes or typed ("Bench 80kg 3x8", "Squat 100 5 5 5", a lift with
   its sets on the lines under it) read into lifts, checked by you, then saved as the log sheet saves.
   No model and no network: words are matched to lifts, numbers to sets, reps and weight.
   - What it can't read it says so, and leaves out; it never makes a number up.
   - A line that reads two ways ("10x10") shows the likelier one, with the other a tap away.
   - A name it doesn't know is picked once, and kept in settings:quickNames. */

// MARK: the names

/// Which lift a typed name means.
public struct QuickNames {
    public enum Match: Equatable {
        case sure(String)
        /// Close, not certain: the lift to ask about.
        case maybe(String)
        case unknown
    }
    public static let key = "settings:quickNames"
    let remembered: [String: String]
    let own: [String: String]
    let planned: [String]
    let exact: [String: String]
    let bodyweight: Set<String>
    /// Lifts done with a bar and plates, so "20 kg each side" is the bar and both.
    let barbell: Set<String>
    /// Every word a lift's name can have, to put a slip of the thumb right.
    let vocabulary: Set<String>
    public func isBarbell(_ lift: String?) -> Bool { lift.map { barbell.contains($0) } ?? false }
    public func isBodyweight(_ lift: String?) -> Bool { lift.map { bodyweight.contains($0) } ?? false }
    let library: [(name: String, words: Set<String>)]

    public init(_ t: Today) {
        var r: [String: String] = [:]
        for m in t.records.object(Self.key) ?? JSONObject() { if let s = m.value.string { r[m.key] = s } }
        remembered = r
        planned = t.plannedExercises.compactMap { $0.string("name") }
        var o: [String: String] = [:]
        for k in t.records.keys(prefix: "training:") {
            guard let s = t.records.object(k), s.string("type") == "strength" else { continue }
            for e in s.objects("exercises") ?? [] { if let n = e.string("name"), !n.isEmpty { o[Self.norm(n)] = n } }
        }
        for n in planned { o[Self.norm(n)] = n }
        own = o
        let lib = t.content.planLibraries["EXERCISE_LIBRARY"]
        var bw: Set<String> = [], bar: Set<String> = []
        var ex: [String: String] = [:], list: [(String, Set<String>)] = []
        for id in t.content.libraryOrder {
            let name = lib[id]["name"].text
            guard !name.isEmpty else { continue }
            if lib[id]["equipment"].arr.contains(where: { $0.text == "bodyweight" }) { bw.insert(name) }
            if lib[id]["equipment"].arr.first?.text == "barbell" { bar.insert(name) }
            for a in [name] + lib[id]["aliases"].arr.map(\.text) {
                let n = Self.norm(a)
                if ex[n] == nil || a == name { ex[n] = name }
                list.append((name, Set(n.split(separator: " ").map(String.init))))
            }
        }
        exact = ex; library = list; bodyweight = bw; barbell = bar
        let known: [String] = Array(ex.keys) + Array(Self.bare.keys) + Array(o.keys) + Array(Self.short.values)
        vocabulary = Set(known.flatMap { $0.split(separator: " ").map(String.init) })
    }

    /// Gym shorthand, a word at a time.
    static let short: [String: String] = [
        "db": "dumbbell", "dbs": "dumbbell", "dumbell": "dumbbell", "bb": "barbell", "kb": "kettlebell", "bw": "bodyweight",
        "inc": "incline", "lat": "lateral", "lats": "lateral", "tri": "tricep", "bi": "bicep", "ext": "extension", "sl": "single leg", "cg": "close grip",
        "ham": "hamstring", "delt": "delt", "ohp": "overhead press", "rdl": "romanian deadlift", "sldl": "romanian deadlift", "dl": "deadlift",
        "bss": "bulgarian split squat", "bp": "bench press", "cgbp": "close grip bench press", "pullup": "pull up", "chinup": "chin up", "chin": "chin up",
        "pushup": "push up", "situp": "sit up", "stepup": "step up", "skullcrusher": "skull crusher", "pulldown": "pulldown", "deadlift": "deadlift", "hipthrust": "hip thrust",
        "pressup": "push up", "hspu": "handstand push up", "facepull": "face pull", "squat": "squat",
    ]
    /// The bare words people write for the plain lift.
    static let bare: [String: String] = [
        "bench": "Bench Press", "flat bench press": "Bench Press", "barbell bench press": "Bench Press", "squat": "Back Squat", "row": "Barbell Row",
        "barbell squat": "Back Squat", "press": "Overhead Press", "incline": "Incline Bench Press", "incline bench press": "Incline Bench Press",
        "dumbbell press": "Dumbbell Bench Press", "front squat": "Front Squat", "lateral pulldown": "Lat Pulldown", "lateral pull down": "Lat Pulldown",
        "barbell curl": "Bicep Curl", "dumbbell curl": "Bicep Curl", "hammer": "Hammer Curl", "leg raise": "Hanging Leg Raise", "pull up": "Pull-up",
        "lunge": "Walking Lunge", "tricep rope pushdown": "Tricep Pushdown", "tricep push down": "Tricep Pushdown", "cable row": "Seated Cable Row", "calf": "Calf Raise",
        "incline dumbbell bench": "Incline Dumbbell Press", "incline dumbbell bench press": "Incline Dumbbell Press", "ez bar curl": "Bicep Curl", "ez curl": "Bicep Curl",
        "bulgarian": "Bulgarian Split Squat", "bulgarian squat": "Bulgarian Split Squat", "dumbbell shoulder press": "Dumbbell Shoulder Press", "dumbbell lateral raise": "Lateral Raise",
    ]
    /// Words that don't change which lift it is.
    static let harmless: Set<String> = ["the", "a", "heavy", "light", "paused", "pause", "strict", "flat", "slow", "tempo", "working", "top", "bodyweight", "with", "to", "failure", "superset", "ss"]

    /// Lower case, no punctuation, shorthand written out, plurals dropped.
    static func norm(_ s: String) -> String {
        let t = s.lowercased().replacingOccurrences(of: "[\u{2019}'().,:#*_]", with: "", options: .regularExpression)
            .replacingOccurrences(of: "[\\-\u{2010}-\u{2015}+&]", with: " ", options: .regularExpression)
        return t.split(whereSeparator: \.isWhitespace).map { w -> String in
            var x = String(w)
            if let e = short[x] { return e }
            if x == "ups" || (x.count > 3 && x.hasSuffix("s")), !x.hasSuffix("ss") { x.removeLast() }
            if x == "flye" { x = "fly" }
            if x == "crunche" || x == "lunge" { x = String(x.prefix(6)) == "crunch" ? "crunch" : x }
            return short[x] ?? x
        }.joined(separator: " ")
    }

    /// The lift a name means: as typed, with its equipment put first ("Bench Press (Barbell)"), or
    /// with one slip of the thumb put right ("Benhc").
    public func match(_ typed: String, slips: Bool = true) -> Match {
        let m = plainMatch(typed)
        if case .sure = m { return m }
        var w = Self.norm(typed).split(separator: " ").map(String.init)
        if w.count > 1, let e = w.last, ["barbell", "dumbbell", "cable", "machine", "kettlebell"].contains(e) {
            let rest = w.dropLast().joined(separator: " ")
            if case .sure(let n) = plainMatch(e + " " + rest) { return .sure(n) }
            if e == "barbell", case .sure(let n) = plainMatch(rest), barbell.contains(n) { return .sure(n) }
            return m
        }
        guard slips else { return m }
        var fixed = false
        for i in w.indices where w[i].count >= 5 && !vocabulary.contains(w[i]) && !Self.harmless.contains(w[i]) {
            let near = vocabulary.filter { $0.first == w[i].first && Self.oneSlip($0, w[i]) }
            guard near.count == 1, let n = near.first else { return m }
            w[i] = n; fixed = true
        }
        if fixed, case .sure(let n) = plainMatch(w.joined(separator: " ")) { return .sure(n) }
        return m
    }
    /// One letter missing, added or changed, or two next to each other the wrong way round.
    static func oneSlip(_ a: String, _ b: String) -> Bool {
        let x = Array(a), y = Array(b)
        guard abs(x.count - y.count) <= 1, x != y else { return false }
        let i = zip(x, y).prefix { $0 == $1 }.count
        let p = Array(x[i...]), q = Array(y[i...])
        if p.count > q.count { return Array(p.dropFirst()) == q }
        if p.count < q.count { return p == Array(q.dropFirst()) }
        return p.dropFirst() == q.dropFirst() || (p.count > 1 && p[0] == q[1] && p[1] == q[0] && p.dropFirst(2) == q.dropFirst(2))
    }

    func plainMatch(_ typed: String) -> Match {
        let n = Self.norm(typed)
        guard !n.isEmpty else { return .unknown }
        if let r = remembered[n] { return .sure(r) }
        if let o = own[n] { return .sure(o) }
        let w = Set(n.split(separator: " ").map(String.init))
        // Short for one of today's lifts: "squat" on a front squat day.
        if exact[n] == nil || Self.bare[n] != nil {
            let hits = planned.filter { w.isSubset(of: Set(Self.norm($0).split(separator: " ").map(String.init))) }
            if hits.count == 1 { return .sure(hits[0]) }
        }
        if let b = Self.bare[n] { return .sure(b) }
        if let e = exact[n] { return .sure(e) }
        if let s = library.first(where: { $0.words == w }) { return .sure(s.name) }
        let core = w.subtracting(Self.harmless)
        if core.count < w.count, !core.isEmpty {
            let c = n.split(separator: " ").map(String.init).filter { !Self.harmless.contains($0) }.joined(separator: " ")
            if let x = own[c] ?? Self.bare[c] ?? exact[c] { return .sure(x) }
        }
        // The nearest by shared words, to ask about.
        var best: String?, top = 0.0
        for l in library {
            let s = Double(l.words.intersection(core).count) / Double(max(1, l.words.union(core).count))
            if s > top { top = s; best = l.name }
        }
        if top >= 0.5, let best { return .maybe(best) }
        return .unknown
    }

    /// The record that keeps a picked name.
    public static func remember(_ typed: String, as lift: String, records: RecordBag) -> RecordWrite {
        var o = records.object(key) ?? JSONObject()
        o[norm(typed)] = .string(lift)
        return (key, .object(o))
    }
}

// MARK: the numbers

/// One line's numbers, read as sets.
struct QuickNumbers {
    struct Group: Equatable { var sets: Double, reps: Double, kg: Double?, body = false, carry = false }
    enum Kind { case plain, weight, body, seconds }
    struct Value { var n: Double, kind: Kind }
    /// Values joined by ×, and an @ weight after them. Each value may be a list ("8/8/7").
    struct Chain { var parts: [[Value]], at: Value? }
    enum Two: CaseIterable { case setsReps, repsSets, weightReps, repsWeight }
    enum Three: CaseIterable { case setsRepsWeight, weightSetsReps, weightRepsSets }
    struct Mode { var two: Two, three: Three, firstIsWeight: Bool }

    static func rx(_ p: String) -> NSRegularExpression { try! NSRegularExpression(pattern: p, options: [.caseInsensitive]) }
    static let token = rx("\\+?(\\d+(?:\\.\\d+)?)\\s*(kilograms?|kilos?|kgs?|lbs?|pounds?|seconds?|secs?|s\\b)?|\\b(bodyweight|bw)\\b|(x|@)|(/)")

    /// The line's chains; nil when something in it has no meaning here (a rep range).
    static func chains(_ s: String, units: Units) -> [Chain]? {
        let ns = s as NSString
        var out: [Chain] = [], join: Character? = nil, end = 0
        for m in token.matches(in: s, range: NSRange(location: 0, length: ns.length)) {
            let gap = ns.substring(with: NSRange(location: end, length: m.range.location - end))
            if gap.contains(where: { !$0.isWhitespace && !",|&".contains($0) }) { return nil }
            end = m.range.location + m.range.length
            if m.range(at: 4).location != NSNotFound {
                guard join == nil, !out.isEmpty || ns.substring(with: m.range(at: 4)) == "@" else { return nil }
                join = ns.substring(with: m.range(at: 4)) == "@" ? "@" : "x"; continue
            }
            if m.range(at: 5).location != NSNotFound { guard join == nil, !out.isEmpty else { return nil }; join = "/"; continue }
            var v = Value(n: 0, kind: .body)
            if m.range(at: 1).location != NSNotFound {
                v = Value(n: Double(ns.substring(with: m.range(at: 1))) ?? 0, kind: .plain)
                if m.range(at: 2).location != NSNotFound {
                    let u = ns.substring(with: m.range(at: 2)).lowercased()
                    if u.hasPrefix("k") { v.kind = .weight }
                    else if u.hasPrefix("l") || u.hasPrefix("p") { v = Value(n: Units.round3(v.n * Units.kgPerLb), kind: .weight) }
                    else { v.kind = .seconds }
                }
                // "bw+20" and "+20": 20 kg on the belt.
                if ns.substring(with: m.range).hasPrefix("+") {
                    if v.kind == .plain { v = Value(n: units.kg(v.n), kind: .weight) }
                    if join == nil, let l = out.last, l.at == nil, l.parts.count == 1, l.parts[0].count == 1, l.parts[0][0].kind == .body { out.removeLast() }
                }
            }
            switch join {
            case "x": out[out.count - 1].parts.append([v])
            case "@": if out.isEmpty { out.append(Chain(parts: [[v]], at: nil)) } else { out[out.count - 1].at = v }
            case "/": let c = out.count - 1; guard out[c].at == nil else { return nil }; out[c].parts[out[c].parts.count - 1].append(v)
            default: out.append(Chain(parts: [[v]], at: nil))
            }
            join = nil
        }
        let rest = ns.substring(from: end)
        if join != nil || rest.contains(where: { !$0.isWhitespace && !",|&".contains($0) }) { return nil }
        return out
    }

    /// A lift's lines read one way, or nil when that way doesn't fit.
    static func read(_ lines: [[Chain]], _ mode: Mode, units: Units) -> [Group]? {
        var out: [Group] = []
        var kg: Double? = nil, body = false, known = false
        func w(_ v: Value) -> Double { v.kind == .plain ? units.kg(v.n) : v.n }
        func weighs(_ v: Value) -> Bool { v.kind == .weight || v.kind == .body }
        func set(_ v: Value) { kg = v.kind == .body ? nil : w(v); body = v.kind == .body; known = true }
        func add(_ s: Double, _ r: Double) { out.append(Group(sets: s, reps: r, kg: kg, body: body, carry: !known)) }
        /// A weight written after its sets goes back to them.
        func back(_ v: Value) -> Bool {
            guard out.contains(where: \.carry) else { return false }
            for i in out.indices where out[i].carry { out[i].kg = v.kind == .body ? nil : w(v); out[i].body = v.kind == .body; out[i].carry = false }
            return true
        }
        for line in lines {
            var i = 0
            while i < line.count {
                let c = line[i]; defer { i += 1 }
                let singles = line[(i + 1)...].prefix { $0.parts.count == 1 && $0.at == nil && $0.parts[0].allSatisfy { $0.kind == .plain } }
                switch c.parts.count {
                case 1:
                    let p = c.parts[0]
                    if let a = c.at {   // "8 @ 80", "8/8/7 @ 80"
                        guard !p.contains(where: weighs) else { return nil }
                        let k = (kg, body, known); set(a); for v in p { add(1, v.n) }; (kg, body, known) = k
                        for q in out.indices where out[q].carry { out[q].kg = w(a); out[q].carry = false }
                        continue
                    }
                    if p.count == 1 {
                        let v = p[0]
                        if v.kind == .seconds, i + 1 < line.count, line[i + 1].parts.count > 1 { set(Value(n: v.n, kind: .plain)); continue }   // "30s 3x10"
                        if weighs(v) { if !known, back(v) { continue }; set(v); continue }
                        if v.kind == .plain, i + 1 < line.count, line[i + 1].parts.count == 2, line[i + 1].at == nil, !line[i + 1].parts.joined().contains(where: weighs), mode.two == .setsReps || mode.two == .repsSets { set(v); continue }   // "80 3x8"
                        if v.kind == .plain, i > 0, line[i - 1].parts.count == 2, !known, singles.isEmpty, let l = out.last, v.n > l.reps * 1.5 || v.n >= 20 { if back(v) { continue } }   // "3x8 80"
                        if v.kind == .plain, i == 0, mode.firstIsWeight, line.count > 1, !line.dropFirst().contains(where: { $0.parts.count == 1 && $0.parts[0].contains(where: weighs) }) { set(v); continue }   // "100 5 5 5"
                    } else if p.contains(where: weighs) { return nil }
                    for v in p { add(1, v.n) }
                case 2:
                    var a = c.parts[0], b = c.parts[1]
                    // "3x60s": a hold is never a weight.
                    if a.contains(where: { $0.kind == .seconds }) || (mode.two != .setsReps && b.contains { $0.kind == .seconds }) { return nil }
                    if let at = c.at {
                        guard !(a + b).contains(where: weighs), a.count == 1 else { return nil }
                        if mode.two == .repsSets, b.count == 1 { swap(&a, &b) } else if mode.two != .setsReps { return nil }
                        guard b.count == 1 || Double(b.count) == a[0].n else { return nil }
                        let k = (kg, body, known); set(at)
                        if b.count == 1 { add(a[0].n, b[0].n) } else { for v in b { add(1, v.n) } }
                        (kg, body, known) = k; continue
                    }
                    if a.contains(where: weighs) || b.contains(where: weighs) || (mode.two == .weightReps && !known) || (mode.two == .repsWeight && !known) {
                        let written = a.contains(where: weighs) || b.contains(where: weighs)
                        if b.contains(where: weighs) || (!written && mode.two == .repsWeight) { swap(&a, &b) }   // reps × weight
                        guard !b.contains(where: weighs), a.count == 1 || b.count == 1 || a.count == b.count else { return nil }
                        let k = (kg, body, known)
                        for q in 0..<max(a.count, b.count) { set(a[min(q, a.count - 1)]); add(1, b[min(q, b.count - 1)].n) }
                        // "80x8, 8, 7": the reps after it keep its weight.
                        for s in singles { add(1, s.parts[0][0].n); i += 1 }
                        (kg, body, known) = k
                        continue
                    }
                    if mode.two == .weightReps || mode.two == .repsWeight { return nil }
                    if mode.two == .repsSets { guard b.count == 1 else { return nil }; swap(&a, &b) }
                    guard a.count == 1 else { return nil }
                    if b.count > 1 { guard Double(b.count) == a[0].n else { return nil }; for v in b { add(1, v.n) }; continue }
                    // "3x8,8,6": three sets, and the reps of each.
                    if mode.two == .setsReps, !singles.isEmpty, Double(singles.count + 1) == a[0].n {
                        add(1, b[0].n); for s in singles { add(1, s.parts[0][0].n); i += 1 }; continue
                    }
                    add(a[0].n, b[0].n)
                case 3:
                    guard c.at == nil, c.parts.allSatisfy({ $0.count == 1 }) else { return nil }
                    let p = c.parts.map { $0[0] }
                    let (s, r, x): (Value, Value, Value)
                    switch mode.three {
                    case .setsRepsWeight: (s, r, x) = (p[0], p[1], p[2])
                    case .weightSetsReps: (s, r, x) = (p[1], p[2], p[0])
                    case .weightRepsSets: (s, r, x) = (p[2], p[1], p[0])
                    }
                    guard !weighs(s), !weighs(r) else { return nil }
                    let k = (kg, body, known); set(x); add(s.n, r.n); (kg, body, known) = k
                default: return nil
                }
            }
        }
        // Sets with no weight of their own beside ones that have it take the last one named before them.
        var last: Group? = nil
        for i in out.indices {
            if out[i].carry, let l = last { out[i].kg = l.kg; out[i].body = l.body; out[i].carry = false }
            if !out[i].carry { last = out[i] }
        }
        guard !out.isEmpty, out.allSatisfy({ $0.sets >= 1 && $0.sets <= 10 && $0.sets == $0.sets.rounded() && $0.reps >= 1 && $0.reps <= 300 && $0.reps == $0.reps.rounded() && ($0.kg ?? 1) > 0 && ($0.kg ?? 1) <= 600 }),
              out.reduce(0, { $0 + $1.sets }) <= 20 else { return nil }
        return out
    }

    /// How unlikely a reading is (0: as people train), against last time's weight.
    static func cost(_ g: [Group], _ m: Mode, lastKg: Double?, bodyweight: Bool = false, units: Units) -> Double {
        var c = 0.0
        for x in g {
            c += x.sets <= 5 ? 0 : x.sets <= 6 ? 0.5 : 2
            c += x.reps >= 5 && x.reps <= 15 ? 0 : x.reps <= 30 ? 0.5 : 2
            guard let k = x.kg else { continue }
            let n = units.shownWeight(k)
            if !bodyweight { c += n >= 20 ? 0 : n >= 10 ? 0.5 : n > 5 ? 1.5 : 4 }   // 5 kg on the belt is as likely as 20
            if let l = lastKg, l > 0 { let r = max(k, l) / min(k, l); c += r > 2 ? 1.5 : r < 1.3 ? -0.75 : 0 }
        }
        c /= Double(g.count)
        c += [Two.setsReps: 0, .weightReps: 0, .repsSets: 0.8, .repsWeight: 1][m.two]! + [Three.setsRepsWeight: 0, .weightRepsSets: 0.3, .weightSetsReps: 0.4][m.three]!
        return c + (m.firstIsWeight ? 0 : 0.6)
    }

    /// Every way the lines read, likeliest first, each once.
    static func readings(_ lines: [[Chain]], lastKg: Double?, bodyweight: Bool = false, units: Units) -> [(sets: [LogSheet.SetRow], cost: Double)] {
        var all: [(sets: [LogSheet.SetRow], cost: Double)] = []
        // "10 8 6": reps, unless the first is a weight worth the name.
        let first = lines.first { $0.count > 1 && $0.allSatisfy { $0.parts.count == 1 && $0.at == nil } }?.first?.parts[0]
        // "8 12 12 12", "10 12,12,10": the odd one first, lighter than the reps, is the weight.
        let nums: [Double] = lines.count == 1 ? lines[0].flatMap { $0.parts.count == 1 && $0.at == nil ? $0.parts[0].map(\.n) : [] } : []
        let odd = !bodyweight && nums.count >= 3 && nums[0] < 20 && nums[1] == nums[2] && nums[0] <= nums[1] * 0.85
        let light = !odd && first.map { $0.count == 1 && $0[0].kind == .plain && ($0[0].n < 20 || bodyweight) } ?? false
        for t in Two.allCases { for h in Three.allCases { for f in [true, false] {
            let m = Mode(two: t, three: h, firstIsWeight: f)
            guard let g = read(lines, m, units: units) else { continue }
            let rows = g.flatMap { x in Array(repeating: LogSheet.SetRow(reps: x.reps, weight: x.kg, done: true), count: Whole.int(x.sets, 0...100)) }
            let c = cost(g, m, lastKg: lastKg, bodyweight: bodyweight, units: units) + (light && f ? 1.5 : 0) - (odd && f ? 2 : 0)
            if let i = all.firstIndex(where: { $0.sets == rows }) { all[i].cost = min(all[i].cost, c) } else { all.append((rows, c)) }
        } } }
        return all.enumerated().sorted { $0.element.cost != $1.element.cost ? $0.element.cost < $1.element.cost : $0.offset < $1.offset }.map(\.element)
    }
}

// MARK: the note

public struct QuickLog {
    public struct Entry: Equatable, Identifiable {
        public var id: Int
        /// The name as typed, and its lines.
        public var typed: String, raw: String
        public var match: QuickNames.Match
        public var sets: [LogSheet.SetRow]
        /// The other way the numbers read.
        public var other: [LogSheet.SetRow]?
        public var rir: Int?
        /// Why the numbers could not be read.
        public var problem: String?
        /// A lift already saved in this session, which this takes the place of.
        public var replaces = false
        /// Done with no weight as a rule, so sets without one need no remark.
        public var bodyweight = false
        public var lift: String? { if case .sure(let n) = match { return n }; return nil }
        public var ready: Bool { lift != nil && problem == nil && !sets.isEmpty }
    }
    public var entries: [Entry] = []
    /// Words left out: headings, dates, comments, warm-up sets.
    public var skipped: [String] = []
    public let today: Today
    public let units: Units
    public var ready: [Entry] { entries.filter(\.ready) }

    /// The session it saves to: the day's lifting session, else a free slot.
    public static func session(day: AppDay, records: RecordBag, content: EngineContent) -> Today {
        Today(day: day, records: records, content: content, sessionType: "strength")
    }

    /// `swapped`: entries (by their raw lines) shown the other way round.
    public init(_ text: String, _ t: Today, names: QuickNames? = nil, swapped: Set<String> = []) {
        today = t
        units = Units(t.records)
        let names = names ?? QuickNames(t)
        struct Raw { var name: String, lines: [String], data: [String], rir: Int?, sides = false, assisted = false, most = false }
        var raws: [Raw] = [], cur: Raw? = nil
        func flush() {
            guard let c = cur else { return }
            // A name alone is a heading ("Push day") unless it is a lift still to be filled in.
            var isLift = !c.data.isEmpty || c.most || Self.twoLifts(c.name, names)
            if case .sure = names.match(c.name, slips: false) { isLift = true }
            if isLift { raws.append(c) } else { skipped.append(c.name) }
            cur = nil
        }
        let typed: [String] = text.components(separatedBy: CharacterSet(charactersIn: "\n\r;")).flatMap { Self.lifts($0, names) }
        for rawLine in typed {
            let line = Self.clean(rawLine)
            if line.isEmpty { continue }
            if Self.isDate(line) || QuickText.isHeading(line) { flush(); skipped.append(line); continue }
            // How long it took, or when: not a set (but a minute's plank is).
            let hold = cur.map { QuickText.isHold($0.name) && $0.data.isEmpty } ?? false
            if QuickText.isTime(line), !hold { skipped.append(line); continue }
            if Self.has("^(warm ?-?up|wu\\b|w/u)", line) { skipped.append(line); continue }
            let still = QuickText.noRest(line)
            if still.trimmingCharacters(in: CharacterSet(charactersIn: " ,.-")).isEmpty { skipped.append(line); continue }
            var (body, rir) = Self.effort(still)
            // What a tidied line no longer shows: plates on each side, a weight taken off, a set to the max.
            let sides = Self.has(QuickText.eachSide, body), assisted = Self.has(QuickText.assisted, body)
            body = Self.sub(body, "\\b(amrap|max)\\s*[:=]?\\s*(?=\\d)", "")
            let most = Self.has("\\bamrap\\b|\\d\\s*x\\s*(amrap|max|failure|fail|f)\\b", body)
            body = Self.tidy(QuickText.numbers(body))
            let first = body.first { !$0.isWhitespace }
            var name = "", data = body
            if let f = first, f.isNumber || f == "+" || f == "@" || Self.has("^(bw|bodyweight)\\b(?! *[a-z])", body) {
                // Numbers first: more sets of the lift above, or "3x8 bench 80kg".
                if let r = Self.words(body) {
                    let w = (body as NSString).substring(with: r)
                    let m = names.match(w)
                    if m != .unknown || cur == nil {
                        name = w; data = (body as NSString).replacingCharacters(in: r, with: " ")
                    }
                }
            } else {
                let at = body.range(of: "(?<![a-z0-9/])[+@]?\\d|\\b(bw|bodyweight)\\b(?= *[x+@\\d,]| *$)|@", options: [.regularExpression, .caseInsensitive])
                name = String(body[..<(at?.lowerBound ?? body.endIndex)]); data = at.map { String(body[$0.lowerBound...]) } ?? ""
            }
            name = name.trimmingCharacters(in: CharacterSet(charactersIn: " :-\u{2212}\u{2013}\u{2014},.=x"))
            if !name.isEmpty { flush() }
            // Words after the numbers are a comment ("felt good"); sets after its comma go on.
            while let r = Self.words(data) {
                let ns = data as NSString
                let after = ns.substring(from: r.location + r.length)
                if Self.has("^\\s*[,.|]\\s*\\d+(\\.\\d+)?\\s*(\(QuickText.unit)|x\\s*\\d)", after) {
                    let rest = CharacterSet(charactersIn: " ,.|")
                    skipped.append(ns.substring(with: r))
                    data = ns.substring(to: r.location).trimmingCharacters(in: rest) + ", " + after.trimmingCharacters(in: rest)
                    continue
                }
                let cut = ns.substring(from: r.location).trimmingCharacters(in: .whitespaces)
                if !(most && Self.has("^(amrap|max|fail)", cut)) { skipped.append(cut) }
                data = ns.substring(to: r.location)
            }
            data = data.trimmingCharacters(in: CharacterSet(charactersIn: " :,.-\u{2212}\u{2013}\u{2014}="))
            if !name.isEmpty { cur = Raw(name: name, lines: [], data: [], rir: nil) }
            guard cur != nil else { skipped.append(line); continue }
            cur!.lines.append(line)
            if !data.isEmpty { cur!.data.append(data) }
            if let rir { cur!.rir = rir }
            if sides { cur!.sides = true }
            if assisted { cur!.assisted = true }
            if most { cur!.most = true }
        }
        flush()

        let sheet = LogSheet(t)
        var out: [Entry] = []
        for r in raws {
            let m = names.match(r.name)
            var e = Entry(id: out.count, typed: r.name, raw: r.lines.joined(separator: "\n"), match: m, sets: [], other: nil, rir: r.rir)
            e.bodyweight = names.isBodyweight(e.lift)
            let timed = QuickText.isHold(e.lift ?? r.name)
            var data = r.data
            if timed { data = data.map(QuickText.holds) }
            // The minutes a lift took are not one of its sets.
            else if data.contains(where: { Self.has("\\dx\\d", $0) }) { data = data.map { Self.sub($0, "[, ]*\\b\\d+ *(mins?|minutes?)\\b", "") }.filter { !$0.isEmpty } }
            if e.lift == nil, Self.twoLifts(r.name, names) { e.problem = "Two lifts on one line: write each on its own" }
            else if r.most { e.problem = "Write the reps you did on the max set" }
            else if r.assisted, e.bodyweight || e.lift == nil { e.problem = "Assisted: write the reps without the weight" }
            else if data.isEmpty { e.problem = "No sets yet" }
            else if timed, data.contains(where: { Self.has("\\d *m\\b", $0) }) { e.problem = "Metres: write the reps or seconds instead" }
            else if data.contains(where: { Self.has("\\d *(km|k|mi|miles?|min|mins|minutes?|m)\\b", $0) }) { e.problem = "Runs and timed cardio go under Cardio" }
            else if data.contains(where: { Self.has("(?<![\\d-])\\d+ *- *\\d+(?! *-)", $0) }) { e.problem = "A range: write the reps you did" }
            else if data.contains(where: QuickText.climbs) { e.problem = "Which weight for which set?" }
            else { fill(&e, data, bar: r.sides && names.isBarbell(e.lift), flip: swapped.contains(e.raw)) }
            // The same lift twice in the note is one lift.
            if e.ready, let i = out.firstIndex(where: { $0.ready && Today.histKey($0.lift!) == Today.histKey(e.lift!) }),
               (out[i].sets + e.sets).allSatisfy({ $0.weight == nil }) || (out[i].sets + e.sets).allSatisfy({ $0.weight != nil }) {
                out[i].sets += e.sets; out[i].raw += "\n" + e.raw; out[i].other = nil; out[i].rir = e.rir ?? out[i].rir
                continue
            }
            if let l = e.lift { e.replaces = sheet.lifts.contains { $0.draftBoxes != nil && Today.histKey($0.name) == Today.histKey(l) } }
            out.append(e)
        }
        entries = out
    }

    /// A lift's sets from its numbers, and the other way they read.
    private func fill(_ e: inout Entry, _ given: [String], bar: Bool, flip wanted: Bool) {
        typealias Way = (sets: [LogSheet.SetRow], cost: Double)
        let last = e.lift.flatMap { LogSheet.history($0, today)?.weight.max() }, body = e.bodyweight, units = self.units
        func ways(_ d: [String]) -> [Way] {
            let lines = d.compactMap { QuickNumbers.chains(QuickText.climb($0), units: units) }
            let one = lines.count == 1 && lines[0].count == 1 && lines[0][0].parts.joined().count == 1 && !body
            return one || lines.count != d.count ? [] : QuickNumbers.readings(lines, lastKg: last, bodyweight: body, units: units)
        }
        var data = given, w: [Way] = [], alt: [LogSheet.SetRow]? = nil
        if data.contains(where: { Self.has(QuickText.atEffort, $0) }) {
            // "@8" beside a weight is how hard it was; with no other weight it is the weight.
            let bare = data.map { Self.sub($0, QuickText.atEffort, " ") }, b = ways(bare)
            let weighed = b.first?.sets.allSatisfy { $0.weight != nil } ?? false
            if weighed || (body && !b.isEmpty) {
                // Not certain (a pull-up, "10x10 @8"): the other way is offered.
                if body || b.dropFirst().contains(where: { $0.cost - b[0].cost < 1.6 }) { alt = ways(data).first?.sets }
                let at = data.compactMap { QuickText.groups(QuickText.atEffort + "(?!.*@)", $0)?[1] }.last.flatMap { Double($0) }
                if e.rir == nil, let at { e.rir = min(4, Whole.int((10 - at).rounded(.down))) }
                data = bare; w = b
            }
        }
        if w.isEmpty { w = ways(data) }
        guard let a = w.first else {
            let n = data.compactMap { QuickNumbers.chains($0, units: units) }.joined().flatMap { $0.parts.joined() }.count
            e.problem = n == 1 ? "How many reps?" : "Couldn\u{2019}t read the sets"
            return
        }
        var mine = a.sets, other = alt ?? w.dropFirst().first { $0.cost - a.cost < 1.6 }?.sets
        if bar, mine.allSatisfy({ $0.weight != nil }) {
            // The bar and the plates on both ends; the weight as written is the other way.
            let kg = units.lb ? 45 * Units.kgPerLb : 20
            other = mine
            for i in mine.indices { mine[i].weight = Units.round3(mine[i].weight! * 2 + kg) }
        }
        if other == mine { other = nil }
        let flip = wanted && other != nil
        e.sets = flip ? other! : mine
        e.other = flip ? mine : other
        if e.sets.contains(where: { $0.weight == nil }), e.sets.contains(where: { $0.weight != nil }) {
            e.sets = []; e.other = nil; e.problem = "Can\u{2019}t mix bodyweight and weighted sets in one lift yet"
        }
    }

    // MARK: a line's words

    /// One line's lifts: "Bench 80kg 3x8, Row 60kg 3x10" is two. A line that starts with its
    /// numbers is cut at commas, when every piece names a lift.
    static func lifts(_ s: String, _ names: QuickNames) -> [String] {
        func sure(_ w: String) -> Bool { if case .sure = names.match(w, slips: false) { return true }; return false }
        let t = QuickText.noLabel(clean(s)), ns = t as NSString
        guard let d = t.firstIndex(where: \.isNumber) else { return [t] }
        guard t[..<d].contains(where: \.isLetter) else {
            let p = t.components(separatedBy: CharacterSet(charactersIn: ",/")).map { $0.trimmingCharacters(in: .whitespaces) }
            let each = p.allSatisfy { x in has("\\d", x) && (words(x).map { sure((x as NSString).substring(with: $0)) } ?? false) }
            return p.count > 1 && each ? p : [t]
        }
        let from = NSRange(d..., in: t).location
        guard let r = try? NSRegularExpression(pattern: wordRun, options: [.caseInsensitive]) else { return [t] }
        var cuts: [Int] = []
        for m in r.matches(in: t, range: NSRange(location: 0, length: ns.length)) where m.range.location > from {
            let run = ns.substring(with: m.range), after = ns.substring(from: m.range.location + m.range.length)
            let lead = QuickText.groups("^(?:(?:then|and|plus|superset|ss|with|into|w)\\s+)+", run)?[0] ?? ""
            guard has("^[\\s:\\-\u{2013}(]*(\\d|bw)", after), sure(String(run.dropFirst(lead.count))) else { continue }
            cuts.append(m.range.location + (lead as NSString).length)
        }
        guard !cuts.isEmpty else { return [t] }
        var out: [String] = [], at = 0
        for c in cuts + [ns.length] { out.append(ns.substring(with: NSRange(location: at, length: c - at))); at = c }
        return out.map { sub($0, "(?:[\\s,/|+&]|\\b(?:then|and|plus|superset|ss|with|into)\\b)+$", "") }.filter { !$0.isEmpty }
    }
    /// "bench / row": two lifts by one name.
    static func twoLifts(_ name: String, _ names: QuickNames) -> Bool {
        let p = sub(name, "\\s+(?:and|into|superset|ss|with)\\s+|\\s*[/&+]\\s*", "|").split(separator: "|").map(String.init)
        return p.count > 1 && p.allSatisfy { if case .sure = names.match($0, slips: false) { return true }; return false }
    }

    static func has(_ p: String, _ s: String) -> Bool { s.range(of: p, options: [.regularExpression, .caseInsensitive]) != nil }
    static func sub(_ s: String, _ p: String, _ t: String) -> String { s.replacingOccurrences(of: p, with: t, options: [.regularExpression, .caseInsensitive]) }

    /// No bullet, tick box, list number or "Set 1:".
    static func clean(_ s: String) -> String {
        var t = QuickText.plain(s.replacingOccurrences(of: "\u{00A0}", with: " "))
        t = sub(t, "^([\\-\u{2013}\u{2014}\u{2022}\u{25E6}\u{25AA}*\u{00B7}>\u{2610}\u{2611}\u{2713}\u{2714}]+\\s+|[\u{2022}\u{25E6}\u{25AA}\u{2610}\u{2611}\u{2713}\u{2714}]+|\\[[ x]?\\]\\s*)+", "")
        t = sub(t, "^\\d{1,2}[.)]\\s+", "")
        t = sub(t, "^set\\s*\\d+\\s*[:.)\\-]?\\s*(?=\\S)", "")
        return t.trimmingCharacters(in: .whitespaces)
    }
    /// "RIR 2" or "RPE 8" taken out, as reps in reserve.
    static func effort(_ s: String) -> (String, Int?) {
        // Of a range, the harder end: "RPE 7-8" is 8, "1-2 RIR" is 1.
        for (p, rpe) in [("@?\\s*rpe\\s*[:@]?\\s*(?:\\d+(?:\\.\\d+)?\\s*-\\s*)?(\\d+(?:\\.\\d+)?)", true),
                         ("@?\\s*(?<![\\d\\-])(\\d+)(?:\\s*-\\s*\\d+)?\\s*(?:rir\\b|(?:reps?\\s*)?(?:left )?in (?:the )?(?:tank|reserve))", false),
                         ("@?\\s*\\brir\\s*[:@]?\\s*(\\d+)(?:\\s*-\\s*\\d+)?", false)] {
            guard let g = QuickText.groups(p, s), let r = s.range(of: g[0]) else { continue }
            let n = Double(g[1]) ?? 0
            let v = Whole.int((rpe ? 10 - n : n).rounded(.down))
            return (s.replacingCharacters(in: r, with: " "), v >= 0 && v <= 10 ? min(4, v) : nil)
        }
        return (s, nil)
    }
    /// One way of writing it: × as x, "3 sets of 8" as 3x8, decimal commas as points, no "each side".
    static func tidy(_ s: String) -> String {
        var t = sub(s, "[()\\[\\]]", " ")
        t = sub(t, "(?<=\\d)\\s*[\u{00D7}*\u{2715}\u{2716}]\\s*", " x ")
        t = sub(t, "(?<=[a-z])\\s*[\u{00D7}*\u{2715}\u{2716}]\\s*(?=\\d)", " x ")
        t = sub(t, "(?<![\\d,])(\\d{2,3}),(5|25|75)(?=\\s*(kgs?|lbs?|x)\\b)", "$1.$2")
        t = sub(t, "\\b(each side|per side|each leg|each arm|per leg|per arm|a side|each|/ ?side|/ ?leg|/ ?arm|ea|e/s)\\b", " ")
        t = sub(t, "(\\d+)\\s*sets?\\s*(of|x|@)?\\s*(\\d+)", "$1x$3")
        t = sub(t, "\\b(reps?|sets?)\\b(\\s+(at|with|@)\\b)?", "$2 ")
        t = sub(t, "(?<=\\d)\\s*(reps?|r)\\b", " ")
        t = sub(t, "(?<=\\d|g|b|s|w)\\s+(at|with|for|by|then|and)\\s+(?=\\d|\\+|bw)", " ~$1 ")
        t = sub(t, "~(at|with)", "@"); t = sub(t, "~(for|by)", "x"); t = sub(t, "~(then|and)", ",")
        t = sub(t, "(\\d)\\s*x\\s*(?=\\d|bw)", "$1x")
        // Reps with dashes between them ("8-8-7") are a list; two numbers stay a range.
        while let r = t.range(of: "(?<![\\d-])\\d+(\\s*-\\s*\\d+){2,}", options: .regularExpression) { t.replaceSubrange(r, with: t[r].replacingOccurrences(of: "-", with: "/")) }
        return t.trimmingCharacters(in: .whitespaces)
    }
    static let wordRun = "(?<![a-z])(?!(?:\(units))(?![a-z]))[a-z][a-z'\u{2019}\\-]*(?:[ \\-]+(?!(?:\(units))(?![a-z]))[a-z][a-z'\u{2019}\\-]*)*"
    static let units = "x|kgs?|kilos?|kilograms?|lbs?|pounds?|s|secs?|seconds?|bw|bodyweight|km|k|mi|miles?|m|mins?|minutes?"
    /// The first run of words that are not units, from a line's numbers.
    static func words(_ s: String) -> NSRange? {
        let r = (s as NSString).range(of: wordRun, options: [.regularExpression, .caseInsensitive])
        return r.location == NSNotFound ? nil : r
    }
    static func isDate(_ s: String) -> Bool {
        if has("^\\d{4}-\\d{2}-\\d{2}$|^\\d{1,2}[/.]\\d{1,2}[/.]\\d{2,4}$|^\\d{1,2}/\\d{1,2}$", s) { return true }
        let w = s.lowercased().split(whereSeparator: { !$0.isLetter }).map(String.init)
        return !w.isEmpty && w.allSatisfy(QuickText.days.contains)
    }

    // MARK: showing and saving

    /// "3 × 8 at 80 kg", or each run of sets: "80 kg × 8, 8 · 75 kg × 10".
    public func line(_ e: Entry) -> String { line(e.sets, bodyweight: e.bodyweight) }
    public func line(_ sets: [LogSheet.SetRow], bodyweight: Bool) -> String {
        let u = units, none = bodyweight ? ", bodyweight" : ", no weight"
        guard let f = sets.first else { return "" }
        if sets.allSatisfy({ $0.reps == f.reps && $0.weight == f.weight }) {
            return "\(sets.count) \u{00D7} \(JS.str(f.reps ?? 0))" + (f.weight.map { " at " + u.weight($0) } ?? none)
        }
        var runs: [(kg: Double?, reps: [String])] = []
        for s in sets { let r = JS.str(s.reps ?? 0); if let l = runs.last, l.kg == s.weight { runs[runs.count - 1].reps.append(r) } else { runs.append((s.weight, [r])) } }
        return runs.map { ($0.kg.map { u.weight($0) + " \u{00D7} " } ?? "") + $0.reps.joined(separator: ", ") }.joined(separator: " \u{00B7} ") + (f.weight == nil ? none : "")
    }
    public var button: String {
        let n = ready.count
        if n == 0 { return "Save" }
        return n == entries.count ? "Save \(n) lift\(n == 1 ? "" : "s")" : "Save \(n) of \(entries.count) lifts"
    }

    /// Save: the log sheet on the day's session, holding only these lifts and any already logged
    /// there, saved as the sheet saves. A planned lift you didn't write down is not logged.
    public func save(nowMs: Double, morningScore: Double? = nil) -> [RecordWrite] {
        let list = ready
        guard !list.isEmpty else { return [] }
        var s = LogSheet(today)
        let before = s
        s.lifts = s.lifts.filter { $0.draftBoxes != nil }
        for e in list {
            let name = e.lift!, k = Today.histKey(name)
            var l: LogSheet.Lift
            if let p = before.lifts.first(where: { Today.histKey($0.name) == k }) { l = p }
            else {
                l = s.newLift(name)
                for f in ["sets", "repLow", "repHigh"] { l.exercise[f] = nil }   // no plan: the block takes what was done
            }
            l.sets = e.sets; l.rir = e.rir; l.draftBoxes = nil; l.restoredSets = nil
            if let i = s.lifts.firstIndex(where: { Today.histKey($0.name) == k }) { s.lifts[i] = l } else { s.lifts.append(l) }
        }
        var w = s.saveRecords(nowMs: nowMs, morningScore: morningScore)
        // Both slots planned with something else: their plans stay.
        let d = today.day.today
        if today.block == nil, today.records["weekplan:\(d):\(today.slot)"] != nil {
            w.removeAll { $0.key == "weekplan:\(d):\(today.slot)" || $0.key == "planned_session:\(d)" }
        }
        return w
    }

    /// Made-up note for screenshots.
    public static let demo = "Monday\nBench 80kg 3x8\nSquat\n100x5\n100x5\n105x3\nLat raises 10x10\nCable thingy 25kg 3x12\nOHP 40 8,8,6 felt good"
}

import Foundation
import Engine

/* The flow composer: a port of tools/flow/flow.mjs, line for line where the order of the sums or of the
   chance draws could change an answer. spec/flow.json is the library (tools/flow-dump.mjs writes it from
   moves.txt and chains.txt); spec/flow-answers.json is what the reference gives, and FlowTests checks every
   one. The rules in words are in docs/swift/FLOW.md.

   Where the reference would stop with an error (a shape, focus, style, arc or rung it does not know, a date
   that is not one when an anchor is needed, no candidate that passes the checks), compose gives nil. */

// MARK: - The library

/// One move of the library, as the screens read it.
public struct FlowMove: Equatable, Sendable {
    public let id: String
    public let name: String
    /// The positions it can be done in, in the library's order.
    public let bases: [String]
    /// The position it ends in, when that is not the one it starts in.
    public let exit: String?
    /// The areas it works, each with a share.
    public let areas: [String: Double]
    /// The same, in the library's order.
    public let areaOrder: [String]
    public let cue: String
    /// What it needs (wall, band, bar, roller, step), or nil.
    public let needs: String?
    public let flags: Set<String>
    /// P passive hold, X press and release, M moving, A active, L loaded, C control, R rest.
    public let method: String
    public let family: String
    /// "1" both sides together, "2" each side, "alt" alternating reps.
    public let sides: String
    public let level: Double
}

public struct FlowLibrary: Sendable {
    public enum Failure: Error { case notALibrary, move(String), chain(String) }

    /// Every move, in the library's order.
    public let moves: [FlowMove]
    /// Every chain's id, in the library's order.
    public let chainIds: [String]
    let core: FlowCore
    private let at: [String: Int]

    public func move(_ id: String) -> FlowMove? { at[id].map { moves[$0] } }

    /// Reads spec/flow.json: `{ "moves": [...], "chains": [...] }`. A file that holds that object under
    /// "library" is read too.
    public init(json: Data) throws {
        guard var top = try JSONSerialization.jsonObject(with: json) as? [String: Any] else { throw Failure.notALibrary }
        if let inner = top["library"] as? [String: Any] { top = inner }
        guard let rawMoves = top["moves"] as? [[String: Any]], let rawChains = top["chains"] as? [[String: Any]] else { throw Failure.notALibrary }

        func num(_ v: Any?) -> Double? { (v as? NSNumber)?.doubleValue }
        func dose(_ v: Any?) -> FlowDose? {
            guard let d = v as? [String: Any], let kind = (d["kind"] as? String)?.utf8.first, let secs = num(d["secs"]),
                  let lo = num(d["min"]), let hi = num(d["max"]) else { return nil }
            return FlowDose(reps: kind == UInt8(ascii: "r"), secs: secs, min: lo, max: hi, count: num(d["reps"]), per: num(d["per"]))
        }

        var pub: [FlowMove] = [], inner: [FlowCore.Move] = [], index: [String: Int] = [:]
        var families: [String: Int] = [:], flagBits: [String: UInt64] = [:]
        for raw in rawMoves {
            guard let id = raw["id"] as? String else { throw Failure.notALibrary }
            guard let name = raw["name"] as? String, let baseNames = raw["bases"] as? [String], !baseNames.isEmpty,
                  let pairs = raw["areas"] as? [[Any]], let d = dose(raw["dose"]), let method = raw["method"] as? String, method.utf8.count == 1,
                  let family = raw["family"] as? String, let flags = raw["flags"] as? [String], let level = num(raw["level"]),
                  let cue = raw["cue"] as? String, index[id] == nil else { throw Failure.move(id) }
            let bases = baseNames.compactMap { FlowTables.bases.firstIndex(of: $0) }
            let exitName = raw["exit"] as? String, exit = exitName.flatMap { FlowTables.bases.firstIndex(of: $0) }
            guard bases.count == baseNames.count, (exitName == nil) == (exit == nil) else { throw Failure.move(id) }
            var areas: [FlowCore.Share] = [], byName: [String: Double] = [:], order: [String] = []
            for p in pairs {
                guard p.count == 2, let a = p[0] as? String, let i = FlowTables.areas.firstIndex(of: a), let v = num(p[1]), byName[a] == nil else { throw Failure.move(id) }
                areas.append(.init(a: i, v: v)); byName[a] = v; order.append(a)
            }
            let sides: String
            if let s = raw["sides"] as? String { sides = s } else if let n = num(raw["sides"]) { sides = JS.str(n) } else { throw Failure.move(id) }
            var mask: UInt64 = 0
            for f in flags {
                if flagBits[f] == nil { guard flagBits.count < 64 else { throw Failure.move(id) }; flagBits[f] = 1 << UInt64(flagBits.count) }
                mask |= flagBits[f]!
            }
            if families[family] == nil { families[family] = families.count }
            let needs = raw["needs"] as? String
            index[id] = pub.count
            pub.append(FlowMove(id: id, name: name, bases: baseNames, exit: exitName, areas: byName, areaOrder: order, cue: cue, needs: needs,
                                flags: Set(flags), method: method, family: family, sides: sides, level: level))
            let m = method.utf8.first!
            let neutral = flags.contains("c") || flags.contains("hub") || m == UInt8(ascii: "R")
            inner.append(.init(id: id, name: name, bases: bases, basesMask: bases.reduce(UInt16(0)) { $0 | (1 << UInt16($1)) }, exit: exit ?? -1, areas: areas,
                               dose: d, method: m, family: families[family]!, two: sides == "2", needs: needs, flags: mask, level: level, cue: cue, neutral: neutral))
        }
        var chains: [FlowCore.Chain] = []
        for raw in rawChains {
            guard let id = raw["id"] as? String else { throw Failure.notALibrary }
            guard let name = raw["name"] as? String, let phase = raw["phase"] as? String, let styles = raw["styles"] as? [String],
                  let sides = num(raw["sides"]), let list = raw["moves"] as? [[String: Any]], !list.isEmpty else { throw Failure.chain(id) }
            var items: [FlowCore.Item] = []
            for x in list {
                guard let mid = x["m"] as? String, let i = index[mid], let d = dose(x["dose"]) else { throw Failure.chain(id) }
                items.append(.init(m: i, dose: d))
            }
            chains.append(.init(id: id, name: name, phase: phase, styles: styles, two: sides == 2, items: items))
        }
        moves = pub; at = index; chainIds = chains.map(\.id)
        core = FlowCore(moves: inner, chains: chains, index: index, families: families.count, flagBits: flagBits)
    }
}

/// A dose as the composer carries it: `count` and `per` are the reps and the seconds a rep.
struct FlowDose: Sendable {
    var reps: Bool
    var secs: Double
    var min: Double
    var max: Double
    var count: Double?
    var per: Double?
}

/// The library as the composer reads it: positions, areas, families and flags as numbers.
struct FlowCore: Sendable {
    struct Share: Sendable { let a: Int; let v: Double }
    struct Item: Sendable { let m: Int; let dose: FlowDose }
    struct Move: Sendable {
        let id: String, name: String
        let bases: [Int], basesMask: UInt16
        /// -1 when it ends where it starts.
        let exit: Int
        let areas: [Share]
        let dose: FlowDose
        let method: UInt8
        let family: Int
        let two: Bool
        let needs: String?
        let flags: UInt64
        let level: Double
        let cue: String
        let neutral: Bool
    }
    struct Chain: Sendable { let id: String, name: String, phase: String, styles: [String]; let two: Bool; let items: [Item] }

    let moves: [Move], chains: [Chain], index: [String: Int]
    let families: Int
    let flagBits: [String: UInt64]
    func flag(_ f: String) -> UInt64 { flagBits[f] ?? 0 }
    func chain(_ id: String) -> Chain? { chains.first { $0.id == id } }
}

// MARK: - The tables

enum FlowTables {
    static let bases = ["stand", "wall", "hang", "squat", "lunge", "kneel", "fours", "dog", "prone", "sit", "back", "side"]
    static let stand = 0, hang = 2, squat = 3, lunge = 4, kneel = 5, fours = 6, dog = 7, prone = 8, sit = 9, back = 10, side = 11
    static let level = [3, 3, 3, 2, 2, 2, 1, 1, 0, 0, 0, 0]
    /// On your feet 1, on the ground 0, a squat neither (-1).
    static let height = [1, 1, 1, -1, 0, 0, 0, 0, 0, 0, 0, 0]
    static let near: [String: [String]] = [
        "stand": ["squat", "wall", "hang", "dog"], "wall": ["stand"], "hang": ["stand"], "squat": ["stand", "fours", "sit", "dog"],
        "lunge": ["kneel", "fours", "dog"], "kneel": ["fours", "lunge", "sit", "dog", "prone"], "fours": ["kneel", "dog", "lunge", "prone", "sit", "side", "squat"],
        "dog": ["fours", "lunge", "prone", "stand", "squat", "kneel"], "prone": ["fours", "dog", "kneel", "side", "back"],
        "sit": ["back", "fours", "squat", "side"], "back": ["side", "sit", "prone"], "side": ["back", "sit", "fours", "prone"],
    ]
    /// cost(a, b) at a * 12 + b.
    static let cost: [Int] = {
        var t = [Int](repeating: 0, count: 144)
        for (a, an) in bases.enumerated() { for (b, bn) in bases.enumerated() where a != b {
            if near[an]!.contains(bn) || near[bn]!.contains(an) { t[a * 12 + b] = 1 }
            else if (level[a] == 3 && level[b] == 0) || (level[a] == 0 && level[b] == 3) || a == hang || b == hang { t[a * 12 + b] = 3 }
            else { t[a * 12 + b] = 2 }
        } }
        return t
    }()
    static let ready: [Double] = [3, 5, 8, 12]
    static let switchSides: Double = 4

    static let areas = ["ankles", "calves", "knees", "hips", "hams", "adds", "spine", "shoulders", "chest", "scap", "wrists", "neck"]
    static let focus: [String: [(String, Double)]] = [
        "lower": [("hips", 1), ("hams", 1), ("ankles", 0.7), ("adds", 0.7), ("calves", 0.5), ("knees", 0.5)],
        "upper": [("shoulders", 1), ("spine", 1), ("chest", 0.7), ("scap", 0.6), ("wrists", 0.4), ("neck", 0.4)],
        "full": [("hips", 1), ("hams", 0.8), ("spine", 1), ("shoulders", 0.8), ("ankles", 0.5), ("adds", 0.5), ("chest", 0.4), ("calves", 0.3),
                 ("knees", 0.3), ("scap", 0.3), ("wrists", 0.2), ("neck", 0.2)],
    ]

    static let phases = ["arrive", "open", "work", "close", "rest"]
    static let arrive = 0, open = 1, work = 2, close = 3, rest = 4
    struct Shape { let arcs: [String]; let phases: [Double]; let styles: [String]; var cap: Double? = nil; var ban: [String] = []; var noPassive = false; var quiet = false }
    static let shapes: [String: Shape] = [
        "wake": Shape(arcs: ["up"], phases: [0.07, 0.38, 0.45, 0.10, 0], styles: ["flow", "move", "control"], cap: 25, ban: ["f"]),
        "primer": Shape(arcs: ["up", "stand"], phases: [0, 0.38, 0.52, 0.10, 0], styles: ["move", "control", "flow"], cap: 20, noPassive: true),
        "cooldown": Shape(arcs: ["down"], phases: [0.05, 0.12, 0.66, 0.17, 0], styles: ["flow", "hold"]),
        "wind": Shape(arcs: ["floor"], phases: [0.08, 0.10, 0.60, 0.12, 0.10], styles: ["hold"], quiet: true),
        "focus": Shape(arcs: ["down", "floor"], phases: [0.04, 0.18, 0.60, 0.11, 0.07], styles: ["flow", "hold", "control", "move"]),
        "recover": Shape(arcs: ["down", "floor"], phases: [0.04, 0.18, 0.60, 0.11, 0.07], styles: ["flow", "hold", "move"]),
        "reset": Shape(arcs: ["stand"], phases: [0, 0.33, 0.55, 0.12, 0], styles: ["flow", "control"], cap: 30),
    ]
    /// The levels each phase may sit at, by arc.
    static let stations: [String: [[Int]]] = [
        "down": [[3], [3, 2], [2, 1, 0], [0], [0]],
        "floor": [[0], [0, 1], [1, 2, 0], [0], [0]],
        "up": [[0], [0, 1], [1, 2, 3], [3], [3]],
        "stand": [[3], [3], [3, 2], [3], [3]],
    ]
    static let reversals = ["down": 1, "floor": 0, "up": 1, "stand": 0]

    struct Style { let w: [UInt8: Double]; let hold: Double; let chain: Double }
    private static func by(_ d: [String: Double]) -> [UInt8: Double] { Dictionary(uniqueKeysWithValues: d.map { ($0.key.utf8.first!, $0.value) }) }
    static let styles: [String: Style] = [
        "flow": Style(w: by(["M": 1, "P": 1, "A": 0.6, "C": 0.7, "X": 0.2, "L": 0.3]), hold: 0.8, chain: 1.6),
        "hold": Style(w: by(["P": 1.6, "M": 0.25, "X": 0.4, "A": 0.15, "C": 0.1, "L": 0.05]), hold: 1.6, chain: 1.3),
        "control": Style(w: by(["P": 0.8, "X": 1.5, "A": 1.5, "L": 1.1, "C": 1, "M": 0.5]), hold: 1, chain: 1.5),
        "move": Style(w: by(["M": 1.3, "C": 1.6, "L": 1.1, "A": 0.8, "P": 0.3, "X": 0.1]), hold: 0.7, chain: 1.6),
    ]
    struct Rung { let w: [UInt8: Double]; let max: Double }
    static let rungs: [String: Rung] = [
        "access": Rung(w: by(["P": 1.3, "M": 1.2, "X": 1.2]), max: 2),
        "control": Rung(w: by(["A": 1.5, "C": 1.3, "P": 0.8]), max: 3),
        "load": Rung(w: by(["L": 1.7, "A": 1.2, "C": 1.2, "P": 0.7]), max: 3),
    ]
    static let openFit: [UInt8: Double] = by(["M": 1, "C": 1, "A": 0.6, "R": 0.6, "P": 0.5])
    /// The neutral move after a long hold, by the position the hold ends in.
    static let neutralAfter: [Int: String] = [fours: "tabletop-hip-circles", back: "windshield-wipers", prone: "prone-wipers", sit: "seated-cat-cow",
                                               kneel: "childs-pose", lunge: "tabletop-hip-circles", dog: "dog-pedal"]
    static let floorRank: [Int: Int] = [prone: 0, side: 1, sit: 2, back: 3]
    /// What a warm-up is worth for an area whatever the focus: spine, hips, shoulders.
    static let general: [Double] = [0, 0, 0, 0.3, 0, 0, 0.3, 0.1, 0, 0, 0, 0]
}

// MARK: - Seeded chance

enum FlowChance {
    /// The reference's `hash`: 32 bits, wrapping, over the UTF-16 units.
    static func hash(_ s: String) -> UInt32 {
        let u = Array(s.utf16)
        var h: UInt32 = 1779033703 ^ UInt32(truncatingIfNeeded: u.count)
        for c in u { h = (h ^ UInt32(c)) &* 3432918353; h = (h << 13) | (h >> 19) }
        h = (h ^ (h >> 16)) &* 2246822507
        h = (h ^ (h >> 13)) &* 3266489909
        return h ^ (h >> 16)
    }
    struct Rng {
        var a: UInt32
        init(_ seed: String) { a = FlowChance.hash(seed) }
        mutating func next() -> Double {
            a = a &+ 0x6D2B79F5
            var t = (a ^ (a >> 15)) &* (1 | a)
            t = (t &+ ((t ^ (t >> 7)) &* (61 | t))) ^ t
            return Double(t ^ (t >> 14)) / 4294967296
        }
    }
}

// MARK: - The composer

public enum Flow {
    /// The session for this input: the same one every time. Nil where no session can be built.
    public static func compose(_ o: FlowInput, _ lib: FlowLibrary) -> FlowSession? {
        guard let c = try? FlowComposer(o, lib.core) else { return nil }
        return try? c.run()
    }
}

private struct FlowStop: Error {}

/// Math.min and Math.max: not a number if either is.
@inline(__always) private func jsMin(_ a: Double, _ b: Double) -> Double { a.isNaN || b.isNaN ? .nan : Swift.min(a, b) }
@inline(__always) private func jsMax(_ a: Double, _ b: Double) -> Double { a.isNaN || b.isNaN ? .nan : Swift.max(a, b) }
/// What JavaScript takes as true in a number.
@inline(__always) private func truthy(_ x: Double) -> Bool { x != 0 && !x.isNaN }

/// A chain, or one move on its own, with what it adds up to.
private final class FlowBlock {
    let id: String, name: String
    let phase: Int
    let items: [FlowCore.Item]
    let two: Bool, chain: Bool
    var time = 0.0, w = 0.0
    var areaSecs: [FlowCore.Share] = []
    var methods: [(m: UInt8, t: Double)] = []
    var fam: [Int] = []
    var levels: UInt8 = 0
    var only = false, part = false
    var plain: [Int] = []          // its moves that are not neutral
    var firstBases: UInt16 = 0, allBases: UInt16 = 0
    var still: [FlowCore.Share]?   // nil when the style is unknown and a hold needs it
    var fitWork: Double?           // nil when the style is unknown
    var fitOpen = 0.0, warm = 0.0, novelty = 1.0
    var again = false
    var first: FlowCore.Move

    init(_ id: String, _ name: String, _ phase: Int, _ items: [FlowCore.Item], two: Bool, chain: Bool, _ c: FlowComposer) throws {
        guard let head = items.first else { throw FlowStop() }
        self.id = id; self.name = name; self.phase = phase; self.items = items; self.two = two; self.chain = chain
        first = c.lib.moves[head.m]
        var area = [Double](repeating: 0, count: 12), seen = [Bool](repeating: false, count: 12), order: [Int] = []
        var stillSum = [Double](repeating: 0, count: 12), stillSeen = [Bool](repeating: false, count: 12), stillOrder: [Int] = [], stillFails = false
        var fw = 0.0, fo = 0.0, t = 0.0, fresh = 1.0, workFails = c.style == nil
        for x in items {
            let m = c.lib.moves[x.m], per: Double = two || m.two ? 2 : 1, secs = x.dose.secs * per
            time += secs + 4 * per
            for s in m.areas { if !seen[s.a] { seen[s.a] = true; order.append(s.a) }; area[s.a] += secs * s.v }
            if let i = methods.firstIndex(where: { $0.m == m.method }) { methods[i].t += secs } else { methods.append((m.method, secs)) }
            if !m.neutral { if !fam.contains(m.family) { fam.append(m.family) }; plain.append(x.m); fresh *= c.fresh[x.m] }
            if m.flags & c.fW != 0 { w += secs }
            allBases |= m.basesMask
            if m.method == UInt8(ascii: "P") || m.method == UInt8(ascii: "X") {
                if let s = c.style { for a in m.areas { if !stillSeen[a.a] { stillSeen[a.a] = true; stillOrder.append(a.a) }; stillSum[a.a] += x.dose.secs * per * s.hold * a.v } }
                else if !m.areas.isEmpty { stillFails = true }
            }
            // How well the method suits the style and the rung of the area it mostly works.
            var top = -1, best = 0.0
            for a in m.areas where truthy(c.weight[a.a]) && (top < 0 || a.v > best) { top = a.a; best = a.v }
            var rw = 1.0
            if top >= 0, let v = c.rung[top]?.w[m.method], truthy(v) { rw = v }
            if let s = c.style { fw += x.dose.secs * ((s.w[m.method] ?? 0.5) * rw) }
            let of = FlowTables.openFit[m.method] ?? 0.3
            fo += x.dose.secs * of
            t += x.dose.secs
        }
        areaSecs = order.map { .init(a: $0, v: area[$0]) }
        still = stillFails ? nil : stillOrder.map { .init(a: $0, v: stillSum[$0]) }
        fitWork = workFails ? nil : fw / t
        fitOpen = fo / t
        novelty = pow(fresh, 1 / Double(items.count))
        firstBases = first.basesMask
        for b in first.bases { levels |= 1 << UInt8(FlowTables.level[b]) }
        var g = 0.0
        for s in areaSecs { g += s.v * ((truthy(c.weight[s.a]) ? c.weight[s.a] : 0) / c.sum * 3 + FlowTables.general[s.a]) }
        warm = g / time
        if chain, let last = c.last { again = plain.allSatisfy { last.contains($0) } }
    }
    @inline(__always) func has(_ level: Int) -> Bool { levels & (1 << UInt8(level)) != 0 }
}

private struct FlowWorkStep {
    var m: Int
    var side: UInt8            // 0 both, 1 left, 2 right
    var base: Int, exit: Int   // -1 where the reference has none
    var dose: FlowDose
    var phase: Int
    var block: String
    var blockName: String?
    var two = false, anchor = false
    var lo = 0.0, hi = 0.0, secs = 0.0, ready = 0.0
    var reps: Double?
}

private final class FlowComposer {
    let o: FlowInput, lib: FlowCore
    let shape: FlowTables.Shape
    let focusKey: String, styleName: String, arcName: String, seedBase: String
    let style: FlowTables.Style?
    let st: [[Int]]
    let total: Double
    /// The areas asked for, in the reference's key order.
    let names: [String], weights: [Double]
    /// The same by the library's area number; 0 where not asked for.
    var weight = [Double](repeating: 0, count: 12)
    var rung = [FlowTables.Rung?](repeating: nil, count: 12)
    var need: [Double] = [], needAt = [Double](repeating: 0, count: 12)
    let sum: Double
    var fresh: [Double] = []
    var last: Set<Int>?
    let fW: UInt64, fK: UInt64, fQ: UInt64, fN: UInt64, fE: UInt64
    var avoid: UInt64 = 0
    let avoidW: Bool, avoidK: Bool, avoidQ: Bool, gearWall: Bool
    var baseOk: UInt16 = 0
    var share = [Double](repeating: 0, count: 5)
    var closeBlock: FlowBlock!
    var work: [FlowBlock] = [], opens: [FlowBlock] = []
    var anchor = -1
    var homes: [FlowBlock] = [], anchorAlone: FlowBlock?
    var leadSide: UInt8 = 2

    init(_ o: FlowInput, _ lib: FlowCore) throws {
        self.o = o; self.lib = lib
        // The areas and their order.
        var names: [String] = [], weights: [Double] = []
        if let a = o.areas {
            for k in o.areaOrder ?? [] where a[k] != nil && !names.contains(k) { names.append(k) }
            for k in FlowTables.areas where a[k] != nil && !names.contains(k) { names.append(k) }
            for k in a.keys.sorted(by: { Array($0.utf16).lexicographicallyPrecedes(Array($1.utf16)) }) where !names.contains(k) { names.append(k) }
            weights = names.map { a[$0]! }
        } else {
            guard let f = FlowTables.focus[(o.focus ?? "").isEmpty ? "full" : o.focus!] else { throw FlowStop() }
            names = f.map(\.0); weights = f.map(\.1)
        }
        self.names = names; self.weights = weights
        guard let shape = FlowTables.shapes[o.shape], !names.isEmpty else { throw FlowStop() }
        self.shape = shape
        if let f = o.focus, !f.isEmpty { focusKey = f }
        else { focusKey = names.sorted { Array($0.utf16).lexicographicallyPrecedes(Array($1.utf16)) }.joined(separator: "+") }
        let key = focusKey
        let past = o.history.filter { $0.focus == key && $0.shape == o.shape }
        seedBase = [o.date, o.slot, o.shape, focusKey, String(o.minutes), String(o.again)].joined(separator: "|")
        let base = seedBase

        // The kind of session and the way it travels: whichever this focus has gone longest without.
        let rungNames = names.map { a -> String in let r = o.rung[a] ?? ""; return r.isEmpty ? "access" : r }
        func turn(_ list: [String], _ what: String, _ of: (FlowPast) -> String) throws -> String {
            var r = FlowChance.Rng(base + what), best: String?, top = 0.0
            for k in list {
                let v = Double(past.firstIndex { of($0) == k } ?? 99) + r.next() * 0.5
                if best == nil || v > top { best = k; top = v }
            }
            guard let b = best else { throw FlowStop() }
            return b
        }
        let allLoad = rungNames.allSatisfy { $0 == "load" }
        if let s = o.style, !s.isEmpty { styleName = s } else { styleName = try turn(shape.styles.filter { $0 != "hold" || !allLoad }, "style") { $0.style } }
        if let a = o.arc, !a.isEmpty { arcName = a } else { arcName = try turn(shape.arcs, "arc") { $0.arc } }
        style = FlowTables.styles[styleName]
        guard let st = FlowTables.stations[arcName] else { throw FlowStop() }
        self.st = st
        total = Double(o.minutes) * 60

        var maxLevel = -Double.infinity
        var s = 0.0, big = -Double.infinity
        for (i, a) in names.enumerated() {
            guard let r = FlowTables.rungs[rungNames[i]] else { throw FlowStop() }
            maxLevel = jsMax(maxLevel, r.max)
            s += weights[i]; big = jsMax(big, weights[i])
            if let n = FlowTables.areas.firstIndex(of: a) { weight[n] = weights[i]; rung[n] = r }
        }
        sum = s

        fW = lib.flag("w"); fK = lib.flag("k"); fQ = lib.flag("q"); fN = lib.flag("n"); fE = lib.flag("e")
        let fPk = lib.flag("pk")
        let avoidNames = Set(o.avoid + shape.ban)
        for f in avoidNames { avoid |= lib.flag(f) }
        avoidW = avoidNames.contains("w"); avoidK = avoidNames.contains("k"); avoidQ = avoidNames.contains("q")
        gearWall = o.gear.contains("wall")
        for b in 0..<12 {
            let ok = arcName == "stand" ? (FlowTables.level[b] == 3 && b != FlowTables.hang) || b == FlowTables.squat
                : arcName == "floor" ? FlowTables.height[b] != 1 : true
            if ok { baseOk |= 1 << UInt16(b) }
        }
        for p in 0..<5 { share[p] = shape.phases[p] * total * 0.9 }   // a tenth of the time goes on getting into position

        // What each area is owed, in seconds.
        for (i, a) in names.enumerated() {
            let n = jsMin(240, weights[i] / sum * (share[FlowTables.work] + share[FlowTables.open] * 0.5)) * (weights[i] <= big * 0.4 ? 0.6 : 1)
            need.append(n)
            if let k = FlowTables.areas.firstIndex(of: a) { needAt[k] = n }
        }

        // How fresh a move is: one from the last session of this kind is worth a third, then it climbs back.
        fresh = [Double](repeating: 1, count: lib.moves.count)
        let worth = [0.3, 0.55, 0.8]
        for (i, h) in past.prefix(3).enumerated().reversed() { for id in h.moves { if let m = lib.index[id] { fresh[m] = worth[i] } } }
        if let h = past.first { last = Set(h.moves.compactMap { lib.index[$0] }) }

        // Which moves may be used at all.
        let gear = Set(o.gear), wake = o.shape == "wake", passive = UInt8(ascii: "P")
        let ok: [Bool] = lib.moves.map { m in
            if let n = m.needs, !n.isEmpty, !gear.contains(n) { return false }
            if m.flags & avoid != 0 || !(m.level <= maxLevel) || m.basesMask & baseOk == 0 { return false }
            if shape.quiet && m.flags & fQ == 0 && !m.neutral { return false }
            if shape.noPassive && m.method == passive && m.dose.min > 20 { return false }
            if wake && m.method == passive && m.dose.min > 25 { return false }
            return true
        }

        // The close is fixed by the arc and the style.
        let want = st[FlowTables.close][0] == 3 ? (shape.cap != nil ? "closing-ready" : "closing-up")
            : styleName == "hold" ? "closing-long" : share[FlowTables.close] < 75 ? "closing-short" : "closing"
        guard let cc = lib.chain(want) else { throw FlowStop() }
        closeBlock = try FlowBlock(cc.id, cc.name, FlowTables.close, cc.items, two: false, chain: true, self)

        // The blocks each phase may draw on.
        let down = arcName == "down" || arcName == "floor"
        func blocks(_ phase: Int) throws -> [FlowBlock] {
            let name = FlowTables.phases[phase]
            var out: [FlowBlock] = []
            for c in lib.chains where c.phase == name && c.styles.contains(styleName) && c.items.allSatisfy({ ok[$0.m] }) {
                let b = try FlowBlock(c.id, c.name, phase, c.items, two: c.two, chain: true, self); b.only = c.styles.count <= 2; out.append(b)
            }
            if phase == FlowTables.open {
                for c in lib.chains where c.phase == "open" && c.styles.contains(styleName) {
                    var n = c.items.count - 1
                    while n >= 2 {
                        let part = Array(c.items[0..<n])
                        if part.allSatisfy({ ok[$0.m] }) { let b = try FlowBlock(c.id, c.name, phase, part, two: c.two, chain: true, self); b.part = true; out.append(b) }
                        n -= 1
                    }
                }
            }
            if phase == FlowTables.work {
                for (i, m) in lib.moves.enumerated() where ok[i] && !m.neutral {
                    out.append(try FlowBlock(m.id, m.name, phase, [.init(m: i, dose: m.dose)], two: false, chain: false, self))
                }
            }
            return out.filter { b in
                guard st[phase].contains(where: { b.has($0) }) else { return false }
                if phase != FlowTables.work { return true }
                var on = 0.0, all = 0.0
                for a in b.areaSecs { all += a.v; if truthy(weight[a.a]) { on += a.v } }
                guard on / all >= 0.55 else { return false }
                let x = lib.moves[b.items[b.items.count - 1].m], ends = x.exit >= 0 ? x.exit : x.bases[0]
                return !(down && FlowTables.height[ends] == 1 && !b.has(3))
            }
        }
        work = try blocks(FlowTables.work)
        opens = try blocks(FlowTables.open)

        // The anchor: one deep hold for the lead area, the same one for the whole four weeks, so progress shows.
        var lead = 0
        for i in 1..<names.count where weights[i] > weights[lead] { lead = i }
        let leadName = names[lead], leadAt = FlowTables.areas.firstIndex(of: leadName) ?? -1
        if share[FlowTables.work] > 150 && !shape.noPassive && !wake {
            var cands: [Int] = []
            for (i, m) in lib.moves.enumerated() where ok[i] && m.flags & fPk != 0 {
                let v = m.areas.first { $0.a == leadAt }?.v ?? 0
                if (truthy(v) ? v : 0) >= 0.75 && m.bases.contains(where: { st[FlowTables.work].contains(FlowTables.level[$0]) }) { cands.append(i) }
            }
            cands.sort { lib.moves[$0].id < lib.moves[$1].id }
            if !cands.isEmpty {
                guard let day = FlowComposer.day((o.block ?? "").isEmpty ? o.date : o.block!) else { throw FlowStop() }
                let at = (Double(FlowChance.hash("anchor|" + leadName)) + (day / 28).rounded(.down)).truncatingRemainder(dividingBy: Double(cands.count))
                guard at >= 0 else { throw FlowStop() }
                anchor = cands[Int(at)]
                homes = work.filter { b in b.chain && b.items.contains { $0.m == anchor } && b.time <= share[FlowTables.work] * 0.6 }
                let m = lib.moves[anchor]
                anchorAlone = try FlowBlock(m.id, m.name, FlowTables.work, [.init(m: anchor, dose: m.dose)], two: false, chain: false, self)
            }
        }
        if let day = FlowComposer.day(o.date) { leadSide = (day + Double(o.again)).truncatingRemainder(dividingBy: 2) != 0 ? 1 : 2 }
    }

    /// Days since 1970 for a YYYY-MM-DD the reference's Date.parse would read; nil where it gives no number.
    static func day(_ s: String) -> Double? {
        let u = Array(s.utf8)
        guard u.count == 10, u[4] == 45, u[7] == 45 else { return nil }
        for i in [0, 1, 2, 3, 5, 6, 8, 9] where u[i] < 48 || u[i] > 57 { return nil }
        let m = Int(u[5] - 48) * 10 + Int(u[6] - 48), d = Int(u[8] - 48) * 10 + Int(u[9] - 48)
        guard (1...12).contains(m), (1...31).contains(d), let n = Day.number(s) else { return nil }
        return Double(n)
    }

    @inline(__always) func cost(_ a: Int, _ b: Int) throws -> Int {
        if a == b { return 0 }
        guard a >= 0, b >= 0 else { throw FlowStop() }
        return FlowTables.cost[a * 12 + b]
    }

    func run() throws -> FlowSession {
        var best: (session: FlowSession, score: Double)?
        for i in 0..<16 {
            if let s = try build(seedBase + "#" + String(i)), best == nil || s.score > best!.score { best = s }
        }
        guard let b = best else { throw FlowStop() }
        return b.session
    }

    private func build(_ seed: String) throws -> (session: FlowSession, score: Double)? {
        let lib = self.lib, st = self.st, W = FlowTables.work, O = FlowTables.open
        var r = FlowChance.Rng(seed)
        var had = [Double](repeating: 0, count: 12), still = [Double](repeating: 0, count: 12)
        var usedMoves = [Bool](repeating: false, count: lib.moves.count), usedFam = [Bool](repeating: false, count: lib.families)
        var picked = [[FlowBlock]](repeating: [], count: 5)
        var anchorBlock: FlowBlock?

        func take(_ b: FlowBlock) { picked[b.phase].append(b); for m in b.plain { usedMoves[m] = true }; for f in b.fam { usedFam[f] = true } }
        func count(_ b: FlowBlock) throws {
            for a in b.areaSecs { had[a.a] += a.v }
            guard let s = b.still else { throw FlowStop() }
            for a in s { still[a.a] += a.v }
        }
        func roomFor(_ b: FlowBlock) throws -> Bool {
            guard let s = b.still else { throw FlowStop() }
            for a in s where !(still[a.a] + a.v <= 250) { return false }
            return true
        }
        func gain(_ b: FlowBlock) -> Double {
            var g = 0.0
            for a in b.areaSecs where truthy(needAt[a.a]) { g += jsMin(jsMax(0, needAt[a.a] - had[a.a]), a.v) }
            return g
        }
        func free(_ b: FlowBlock) -> Bool {
            for m in b.plain where usedMoves[m] { return false }
            for f in b.fam where usedFam[f] { return false }
            return true
        }
        func draw(_ scored: [(FlowBlock, Double)]) -> FlowBlock {
            // The three best, the first of equals first, then one of them by its share of their sum.
            var top: [Int] = []
            for _ in 0..<Swift.min(3, scored.count) {
                var at = -1
                for i in scored.indices where !top.contains(i) && (at < 0 || scored[i].1 > scored[at].1) { at = i }
                top.append(at)
            }
            var t = 0.0
            for i in top { t += scored[i].1 }
            var k = r.next() * t
            for i in top { k -= scored[i].1; if k <= 0 { return scored[i].0 } }
            return scored[top[0]].0
        }

        picked[FlowTables.close].append(closeBlock)
        for m in closeBlock.plain { usedMoves[m] = true }

        if anchor >= 0 {
            let b = homes.isEmpty ? anchorAlone! : homes[Int((r.next() * Double(homes.count)).rounded(.down))]
            anchorBlock = b; take(b); try count(b)
        }

        // The main part: whatever best pays down what the areas are owed, for the time it takes.
        var left = share[W], fill = false
        do { var t = 0.0; for b in picked[W] { t += b.time }; left = share[W] - t }
        let top = st[W][st[W].count - 1], up = arcName == "up"
        var guardCount = 0
        while guardCount < 40 && left > 25 {
            defer { guardCount += 1 }
            var scored: [(FlowBlock, Double)] = []
            // Chains first; single moves only once no chain fits, to pay what is still owed.
            for b in work {
                if b.time > left + 20 || !free(b) || (!fill && !b.chain) { continue }
                if try !roomFor(b) || b.again { continue }
                let g = gain(b)
                if g <= 0 { continue }
                let rise = up && b.has(top) && !picked[W].contains(where: { $0.has(top) }) ? 1.8 : 1
                guard let fit = b.fitWork, let s = style else { throw FlowStop() }
                let kind = b.chain ? s.chain * (b.only ? 1.3 : 1) : (picked[W].contains { $0.allBases & b.firstBases != 0 } ? 1.4 : 1)
                scored.append((b, g / b.time * fit * b.novelty * kind * rise * (0.85 + r.next() * 0.3)))
            }
            if scored.isEmpty {
                if fill { break }
                fill = true
                var hands = 0.0
                for b in picked[W] { hands += b.w }
                if hands > 75 && !avoidW && !avoidK {
                    guard let c = lib.chain("wrist-prep") else { throw FlowStop() }
                    try count(FlowBlock(c.id, c.name, O, c.items, two: false, chain: true, self))
                    for x in c.items { usedMoves[x.m] = true }
                }
                continue
            }
            let b = draw(scored); take(b); try count(b); left -= b.time
        }

        // The warm-up: moving, and pointed at the same areas.
        left = share[O]
        var openMoves = [Bool](repeating: false, count: lib.moves.count)
        guardCount = 0
        while guardCount < 4 && left > 30 {
            guardCount += 1
            let can = opens.filter { b in
                !picked[O].contains { $0.id == b.id } && !b.items.contains { openMoves[$0.m] } && b.time <= left + 25 && free(b)
            }
            var bestWarm = 0.0
            for b in can { bestWarm = jsMax(bestWarm, b.warm) }
            // A warm-up has to be about today's areas: nothing under half as apt as the best on offer.
            var scored: [(FlowBlock, Double)] = []
            for b in can where b.warm >= bestWarm * 0.5 && b.warm > 0.12 {
                scored.append((b, b.warm * b.fitOpen * b.novelty * (b.part ? 0.6 : 1) * (0.85 + r.next() * 0.3)))
            }
            if scored.isEmpty { break }
            let b = draw(scored); take(b); try count(b); left -= b.time
            for x in b.items { openMoves[x.m] = true }
        }

        // Weight on the hands later means wrists first.
        var hands = 0.0
        for b in picked[W] { hands += b.w }
        var wristWanted = false
        if hands > 75 && !avoidW && !avoidK && (st[O].contains(1) || st[W].contains(1)) && !picked[O].contains(where: { $0.id == "wrist-prep" }) {
            guard lib.chain("wrist-prep") != nil else { throw FlowStop() }
            wristWanted = true
        }
        func one(_ id: String, _ phase: Int, _ secs: Double) throws -> FlowBlock {
            guard let i = lib.index[id] else { throw FlowStop() }
            let m = lib.moves[i]; var d = m.dose
            d.secs = jsMin(d.max, jsMax(d.min, secs))
            return try FlowBlock(id, m.name, phase, [.init(m: i, dose: d)], two: false, chain: false, self)
        }
        if shape.phases[FlowTables.arrive] != 0 {
            let id = st[FlowTables.arrive][0] == 3 ? "standing-tall-breath"
                : ["slow-breathing-on-your-back", "slow-breathing-on-your-back", "seated-slow-breathing"][Int((r.next() * 3).rounded(.down))]
            picked[FlowTables.arrive].append(try one(id, FlowTables.arrive, share[FlowTables.arrive]))
        }
        if shape.phases[FlowTables.rest] != 0 {
            let id = gearWall && r.next() < 0.4 ? "legs-up-the-wall" : "lie-still"
            picked[FlowTables.rest].append(try one(id, FlowTables.rest, share[FlowTables.rest]))
        }

        // Order: phases in turn; inside one, by the stations of the arc, then by the smallest change of position.
        let lead0 = leadSide, other: UInt8 = lead0 == 1 ? 2 : 1
        var steps: [FlowWorkStep] = []
        var at = -1
        func reach(_ m: FlowCore.Move) -> Double {
            if at < 0 { return 0 }
            var best = Double.infinity
            for b in m.bases where baseOk & (1 << UInt16(b)) != 0 { best = Swift.min(best, Double(FlowTables.cost[at * 12 + b])) }
            return best
        }
        func baseFor(_ m: FlowCore.Move) -> Int {
            var pick = -1, key = (0, 0, 0)
            for b in m.bases where baseOk & (1 << UInt16(b)) != 0 {
                if at < 0 { return b }
                let k = (FlowTables.cost[at * 12 + b], abs(FlowTables.level[at] - FlowTables.level[b]), b == FlowTables.kneel ? 0 : 1)
                if pick < 0 || k < key { pick = b; key = k }
            }
            return pick
        }
        func out(_ b: FlowBlock) -> Int {
            let x = lib.moves[b.items[b.items.count - 1].m]
            return x.exit >= 0 ? x.exit : (x.bases.count == 1 ? x.bases[0] : -1)
        }
        // First the order of the blocks, then the wrist prep in front of the first one that loads the hands, then the steps.
        var seq: [(b: FlowBlock, phase: Int)] = []
        for phase in 0..<5 {
            let order = st[phase]
            struct Key { let b: FlowBlock; let fixed: (Int, Int, Int, Int, Int); let anchor: Int; var reach = 0.0 }
            var pool: [Key] = picked[phase].map { b in
                let station = order.firstIndex { b.has($0) } ?? 9
                let e = b.first.bases[0], x = out(b), leaves = x >= 0 && !b.has(FlowTables.level[x]) ? 1 : 0
                // On the floor: face down, then side, then sitting, then on your back, so the main part ends where the close begins.
                var rank = -1
                if let re = FlowTables.floorRank[e] { rank = re * 10 + (FlowTables.floorRank[x >= 0 ? x : e] ?? re) }
                var t = 0.0
                for m in b.methods { t += m.t }
                let p = b.methods.first { $0.m == UInt8(ascii: "P") }?.t ?? 0, xx = b.methods.first { $0.m == UInt8(ascii: "X") }?.t ?? 0
                let held = (p + xx) / t
                let isAnchor = b === anchorBlock
                let depth = isAnchor ? 3 : held > 0.7 ? 2 : held > 0.3 ? 1 : 0
                return Key(b: b, fixed: (station, phase == O && b.w > 20 ? 1 : 0, rank, leaves, depth), anchor: isAnchor ? 1 : 0)
            }
            func before(_ a: Key, _ b: Key) -> Bool {
                if a.fixed != b.fixed { return a.fixed < b.fixed }
                if a.reach != b.reach { return a.reach < b.reach }
                if a.anchor != b.anchor { return a.anchor < b.anchor }
                return a.b.id < b.b.id
            }
            while !pool.isEmpty {
                for i in pool.indices { pool[i].reach = reach(pool[i].b.first) }
                // A stable sort, as the reference's is.
                if pool.count > 1 {
                    for i in 1..<pool.count { var j = i; let k = pool[i]; while j > 0 && before(k, pool[j - 1]) { pool[j] = pool[j - 1]; j -= 1 }; pool[j] = k }
                }
                let b = pool.removeFirst().b
                seq.append((b, phase))
                let x = out(b); at = x >= 0 ? x : baseFor(b.first)
            }
        }
        if wristWanted, let i = seq.firstIndex(where: { $0.b.w > 60 || $0.b.w > $0.b.time * 0.5 }) {
            var before = 0.0
            let wrists = FlowTables.areas.firstIndex(of: "wrists")!
            for k in 0..<i { before += seq[k].b.areaSecs.first { $0.a == wrists }?.v ?? 0 }
            if before < 40 {
                guard let c = lib.chain(seq[i].b.has(3) ? "wrist-prep-up" : "wrist-prep") else { throw FlowStop() }
                var taken = Set<Int>()
                for x in seq where x.b.chain { for it in x.b.items { taken.insert(it.m) } }
                let list = c.items.filter { !taken.contains($0.m) }, ids = Set(list.map { lib.moves[$0.m].id })
                if !list.isEmpty { seq.insert((try FlowBlock(c.id, c.name, O, list, two: false, chain: true, self), seq[i].phase), at: i) }
                var k = seq.count - 1
                while k >= 0 { if !seq[k].b.chain && ids.contains(seq[k].b.id) { seq.remove(at: k) }; k -= 1 }
            }
        }
        at = -1
        func emit(_ b: FlowBlock, _ x: FlowCore.Item, _ side: UInt8, _ phase: Int) {
            let m = lib.moves[x.m], from = baseFor(m), exit = m.exit >= 0 ? m.exit : from
            steps.append(FlowWorkStep(m: x.m, side: side, base: from, exit: exit, dose: x.dose, phase: phase, block: b.id, blockName: b.chain ? b.name : nil,
                                      two: b.two, anchor: b === anchorBlock && x.m == anchor))
            at = exit
        }
        for (b, phase) in seq {
            if b.two { for side in [lead0, other] { for x in b.items { emit(b, x, lib.moves[x.m].two ? side : 0, phase) } } }
            else { for x in b.items { if lib.moves[x.m].two { emit(b, x, lead0, phase); emit(b, x, other, phase) } else { emit(b, x, 0, phase) } } }
        }

        // A neutral move after a long hip hold or a run of backbends.
        var i = 0
        while i < steps.count {
            defer { i += 1 }
            guard i + 1 < steps.count else { continue }
            let s = steps[i], nx = steps[i + 1], sm = lib.moves[s.m], nm = lib.moves[nx.m]
            if nx.m == s.m || nm.neutral || (nx.phase != W && nx.phase != FlowTables.close) { continue }
            var long = false
            if sm.flags & fN != 0 { guard let sty = style else { throw FlowStop() }; long = s.dose.secs * sty.hold >= 55 }
            let bend = sm.flags & fE != 0 && nm.flags & fE == 0
            let id: String? = bend ? (s.exit == FlowTables.prone ? "childs-pose" : nil) : long ? FlowTables.neutralAfter[s.exit] : nil
            guard let id, let mi = lib.index[id] else { continue }
            let m = lib.moves[mi]
            if m.flags & avoid & ~fQ != 0 { continue }
            let b = m.bases.contains(s.exit) ? s.exit : m.bases[0]
            var d = m.dose
            d.secs = jsMin(d.secs, 20)
            if let n = d.count, truthy(n) { d.count = jsMin(n, 6) } else { d.count = nil }
            steps.insert(FlowWorkStep(m: mi, side: 0, base: b, exit: b, dose: d, phase: s.phase, block: s.block, blockName: s.blockName), at: i + 1)
        }

        // Hands off the floor: after about two and a half minutes of weight on the hands, shake them out before the next move.
        if !avoidQ {
            var run = 0.0
            i = 0
            while i < steps.count {
                defer { i += 1 }
                let s = steps[i]
                run = lib.moves[s.m].flags & fW != 0 ? run + s.dose.secs + 5 : 0
                guard run > 170, i + 1 < steps.count else { continue }
                let nx = steps[i + 1]
                if lib.moves[nx.m].flags & fW != 0 && (nx.block != s.block || (!s.two && nx.m != s.m)) {
                    guard let mi = lib.index["fist-rolls"] else { throw FlowStop() }
                    var b = -1, least = 0
                    for x in [FlowTables.kneel, FlowTables.sit, FlowTables.stand] {
                        let c = try cost(s.exit, x) + cost(x, nx.base)
                        if b < 0 || c < least { b = x; least = c }
                    }
                    let m = lib.moves[mi]; var d = m.dose
                    d.count = 6; d.secs = 24
                    steps.insert(FlowWorkStep(m: mi, side: 0, base: b, exit: b, dose: d, phase: s.phase, block: s.block, blockName: s.blockName), at: i + 1)
                    run = 0
                }
            }
        }

        // Seconds: the style's hold length, then stretch or shrink the holds to land on the clock.
        let cap = truthy(shape.cap ?? 0) ? shape.cap! : 999
        for i in steps.indices {
            let d = steps[i].dose, m = lib.moves[steps[i].m]
            var k = 1.0
            if !m.neutral {   // rest is neutral too
                guard let sty = style else { throw FlowStop() }
                k = sty.hold * (shape.quiet ? 1.2 : 1) * (steps[i].anchor ? 1.25 : 1)
            }
            if d.reps {
                let n = d.count ?? .nan, per = d.per ?? .nan
                steps[i].lo = jsMax(2, (n * 0.6).rounded(.up)) * per
                steps[i].hi = (n * 1.5).rounded(.up) * per
                steps[i].secs = d.secs
            } else {
                steps[i].lo = jsMin(cap, d.min)
                steps[i].hi = jsMin(cap, jsMax(steps[i].lo, d.max))
                steps[i].secs = JS.round(jsMin(steps[i].hi, jsMax(steps[i].lo, d.secs * k)))
            }
        }
        for i in steps.indices {
            if i == 0 { steps[i].ready = 5; continue }
            let p = steps[i - 1], s = steps[i]
            steps[i].ready = p.m == s.m && p.side != s.side ? FlowTables.switchSides : FlowTables.ready[try cost(p.exit, s.base)]
        }
        func length() -> Double { var a = 0.0; for s in steps { a = a + s.secs + s.ready }; return a }
        func twin(_ i: Int) -> Int? {
            let s = steps[i]
            return steps.indices.first { $0 != i && steps[$0].m == s.m && steps[$0].block == s.block && steps[$0].side != 0 && steps[$0].side != s.side }
        }
        for _ in 0..<6 {
            let off = total - length()
            if abs(off) <= 6 { break }
            let flex = steps.indices.filter { off > 0 ? steps[$0].secs < steps[$0].hi : steps[$0].secs > steps[$0].lo }
            if flex.isEmpty { break }
            var room = 0.0
            for i in flex { room += off > 0 ? steps[i].hi - steps[i].secs : steps[i].secs - steps[i].lo }
            let f = jsMin(1, abs(off) / room), sign: Double = off > 0 ? 1 : off < 0 ? -1 : off
            for i in flex { steps[i].secs = JS.round(steps[i].secs + sign * f * (off > 0 ? steps[i].hi - steps[i].secs : steps[i].secs - steps[i].lo)) }
            for i in steps.indices where steps[i].side != 0 { if let t = twin(i) { steps[t].secs = steps[i].secs } }
        }
        for i in steps.indices where steps[i].dose.reps {
            let per = steps[i].dose.per ?? .nan, n = jsMax(2, JS.round(steps[i].secs / per))
            steps[i].reps = n; steps[i].secs = n * per
        }
        for i in steps.indices where steps[i].side != 0 { if let t = twin(i) { steps[t].secs = steps[i].secs; steps[t].reps = steps[i].reps } }

        // The checks. A session that fails one is thrown away and another is tried.
        let len = length()
        if abs(len - total) > jsMax(25, total * 0.04) { return nil }
        var run = 0.0
        for s in steps { run = lib.moves[s.m].flags & fW != 0 ? run + s.secs + s.ready : 0; if run > 300 { return nil } }
        var turns = -1, lastHeight = -2
        for s in steps {
            guard s.base >= 0 else { throw FlowStop() }
            let h = FlowTables.height[s.base]
            if h >= 0 && h != lastHeight { turns += 1; lastHeight = h }
        }
        if turns > (FlowTables.reversals[arcName] ?? 0) { return nil }
        var per = [Double](repeating: 0, count: 12), perOrder: [Int] = [], perSeen = [Bool](repeating: false, count: 12)
        var got = [Double](repeating: 0, count: 12)
        var sides: [String: Double] = [:]
        for s in steps {
            let m = lib.moves[s.m]
            if m.method == UInt8(ascii: "P") || m.method == UInt8(ascii: "X") {
                for a in m.areas { if !perSeen[a.a] { perSeen[a.a] = true; perOrder.append(a.a) }; per[a.a] += s.secs * a.v }
            }
            for a in m.areas { got[a.a] += s.secs * a.v }
            if s.side != 0 { sides[s.block + m.id, default: 0] += s.side == 1 ? s.secs : -s.secs }
        }
        var over = 0.0
        for a in perOrder { over += jsMax(0, per[a] - 300) }
        if sides.values.contains(where: { $0 != 0 }) { return nil }
        var cover = 0.0
        for (i, a) in names.enumerated() {
            let g = FlowTables.areas.firstIndex(of: a).map { got[$0] } ?? 0
            cover += jsMin(1, g / jsMax(1, need[i])) * weights[i]
        }
        cover /= sum
        var travel = 0
        for i in steps.indices where i > 0 { travel += try cost(steps[i - 1].exit, steps[i].base) }
        var kinds: [String] = [], kindSeen = [Bool](repeating: false, count: lib.moves.count)
        for s in steps where !lib.moves[s.m].neutral && !kindSeen[s.m] { kindSeen[s.m] = true; kinds.append(lib.moves[s.m].id) }
        let score = cover * 2 - Double(travel) / Double(steps.count) * 0.6 - over / 600 + Double(kinds.count) * 0.004

        let done = steps.map { s -> FlowStep in
            let m = lib.moves[s.m]
            return FlowStep(id: m.id, name: m.name, side: s.side == 0 ? nil : s.side == 1 ? "L" : "R", base: FlowTables.bases[s.base], secs: JS.int(s.secs),
                            reps: s.reps.flatMap { truthy($0) ? JS.int($0) : nil }, per: s.dose.per.flatMap { truthy($0) ? JS.int($0) : nil },
                            ready: JS.int(s.ready), phase: FlowTables.phases[s.phase], chain: s.blockName, cue: m.cue, method: String(UnicodeScalar(m.method)), anchor: s.anchor)
        }
        let session = FlowSession(date: o.date, shape: o.shape, focus: focusKey, style: styleName, arc: arcName, minutes: o.minutes, seconds: len,
                                  anchor: anchor >= 0 ? lib.moves[anchor].id : nil, steps: done, moves: kinds)
        return (session, score)
    }
}

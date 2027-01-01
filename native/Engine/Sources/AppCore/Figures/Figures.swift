import Foundation
import StoreCore

/* THE EXERCISE FIGURES (index.html, PACEMADE FIGURES): an animated, side-on figure for each
   exercise, drawn in dots, the muscle the exercise works in red.

   The web draws every figure from data: a table of poses (a start, an end, sometimes a middle),
   a map from library ids to poses, the implement, and the name rules that pick a figure for a
   drill's words. tools/figures-dump.mjs reads those tables off the running app into
   spec/figures.json; this file loads them and answers which figure a name gets (PM.idFor).
   FigureRig.swift places the joints, FigureSVG.swift draws them as the same SVG the web writes
   (byte for byte: a test checks a hash of every figure at three points of its move), and the app
   paints that drawing with SwiftUI. */
public enum Figures {
    /// One entry of the pose table (ARC).
    public struct Arc {
        public var a: Pose, b: Pose, m: Pose?
        public var eq: String?, ep: String?
        public var z: [String]?
        public var zo: Bool
        public var boxes: [[String: Double]]   // box: one or several
        public var cab: [String: Double]?
        public var pads: [[Double]]
        public var plat: Bool, fb: Bool
        public var wx: Double?, ext: Double?
    }

    /// A pose: numbers by field name, and `hand` (which hand holds the implement in a 3-D pose).
    public struct Pose {
        public var n: [String: Double] = [:]
        public var hand: String?
        @inline(__always) public subscript(_ k: String) -> Double? { n[k] }
        /// mix(a, b, k): every number in a that b also has moves toward b; the rest is a's, then b's.
        public static func mix(_ a: Pose, _ b: Pose, _ k: Double) -> Pose {
            var o = Pose()
            for (key, av) in a.n { if let bv = b.n[key] { o.n[key] = av + (bv - av) * k } else { o.n[key] = av } }
            for (key, bv) in b.n where o.n[key] == nil { o.n[key] = bv }
            o.hand = a.hand ?? b.hand
            return o
        }
    }

    public struct LibEntry { public var name: String, aliases: [String], area: String?, secondaryArea: String? }

    public final class Tables {
        public let arc: [String: Arc]
        public let map: [String: String]          // library id -> pose name (MAP[id][0])
        public let eqOver: [String: String?]      // EQ_OVER: a different implement, or none
        public let lib: [String: LibEntry]
        public let libOrder: [String]
        public let ids: [String]
        /// The answers in the file, for the tests.
        public let names: [(String, String?)]
        public let hashes: [String: [String]]
        public let ks: [Double]
        let nameFix: [(NSRegularExpression, String?)]
        let rules: [(NSRegularExpression, String)]
        var cache: [String: String?] = [:]
        var fits: [String: String] = [:]
        /// Body/BodyGear.swift: the box each figure's body is drawn in.
        var bodyBoxes: [String: CGRect] = [:], bodyFills: [String: CGRect] = [:]
        /// FigureForms.swift: how strongly an id's fault is posed, and the front views' boxes.
        var faultGains: [String: Double] = [:]
        var frontFits: [String: String] = [:]
        let lock = NSLock()

        public init(json data: Data) throws {
            let root = try JSONParser.parse(bytes: Array(data))
            func num(_ v: JSONValue?) -> Double? { if case .number(let n)? = v { return n.double }; if case .bool(let b)? = v { return b ? 1 : 0 }; return nil }
            func pose(_ v: JSONValue?) -> Pose? {
                guard let o = v?.object else { return nil }
                var p = Pose()
                for m in o.members { if let d = num(m.value) { p.n[m.key] = d } else if let s = m.value.string, m.key == "hand" { p.hand = s } }
                return p
            }
            func dict(_ v: JSONValue?) -> [String: Double]? {
                guard let o = v?.object else { return nil }
                var d: [String: Double] = [:]; for m in o.members { if let x = num(m.value) { d[m.key] = x } }; return d
            }
            func truthy(_ v: JSONValue?) -> Bool {
                switch v { case .bool(let b)?: return b; case .number(let n)?: return n.double != 0; case .string(let s)?: return !s.isEmpty; case .array?, .object?: return true; default: return false }
            }
            var arc: [String: Arc] = [:]
            for m in root["arc"]?.object?.members ?? [] {
                let v = m.value
                guard let a = pose(v["a"]), let b = pose(v["b"]) else { continue }
                var boxes: [[String: Double]] = []
                if let arr = v["box"]?.array { boxes = arr.compactMap(dict) } else if let one = dict(v["box"]) { boxes = [one] }
                arc[m.key] = Arc(a: a, b: b, m: pose(v["m"]), eq: v["eq"]?.string, ep: v["ep"]?.string,
                                 z: v["z"]?.array?.compactMap(\.string), zo: truthy(v["zo"]), boxes: boxes, cab: dict(v["cab"]),
                                 pads: (v["pads"]?.array ?? []).map { ($0.array ?? []).compactMap(num) },
                                 plat: truthy(v["plat"]), fb: truthy(v["fb"]), wx: num(v["wx"]), ext: num(v["ext"]))
            }
            self.arc = arc
            var map: [String: String] = [:]
            for m in root["map"]?.object?.members ?? [] { if let s = m.value.array?.first?.string { map[m.key] = s } }
            self.map = map
            var eqo: [String: String?] = [:]
            for m in root["eqOver"]?.object?.members ?? [] { eqo[m.key] = m.value.string }
            eqOver = eqo
            var lib: [String: LibEntry] = [:], order: [String] = []
            for m in root["lib"]?.object?.members ?? [] {
                let v = m.value
                lib[m.key] = LibEntry(name: v["name"]?.string ?? "", aliases: v["aliases"]?.array?.compactMap(\.string) ?? [],
                                      area: v["area"]?.string, secondaryArea: v["secondaryArea"]?.string)
                order.append(m.key)
            }
            self.lib = lib; libOrder = order
            ids = root["ids"]?.array?.compactMap(\.string) ?? []
            names = (root["names"]?.object?.members ?? []).map { ($0.key, $0.value.string) }
            var hs: [String: [String]] = [:]
            for m in root["svg"]?.object?.members ?? [] { hs[m.key] = m.value.array?.compactMap(\.string) ?? [] }
            hashes = hs
            ks = root["ks"]?.array?.compactMap(num) ?? []
            func rx(_ s: String) -> NSRegularExpression { try! NSRegularExpression(pattern: s) }
            nameFix = (root["nameFix"]?.array ?? []).compactMap { r in r.array.flatMap { a in a.first?.string.map { (rx($0), a.count > 1 ? a[1].string : nil) } } }
            rules = (root["rules"]?.array ?? []).compactMap { r in
                guard let a = r.array, let s = a.first?.string, a.count > 1, let t = a[1].string else { return nil }
                return (rx(s), t)
            }
            // The library's alias list, normalised, for the loose name match (guessTagsFromLibrary).
            var norm: [(String, String)] = []
            for id in order { for al in lib[id]!.aliases { norm.append((Tables.norm(al), id)) } }
            aliasNorm = norm
        }
        let aliasNorm: [(String, String)]

        // MARK: which pose an id draws

        /// entry(): an id's pose. A "d_" id names a pose directly (only those with muscles).
        public func entry(_ id: String) -> Arc? {
            if id.hasPrefix("d_") { let q = arc[String(id.dropFirst(2))]; return q?.z != nil ? q : nil }
            guard let m = map[id] else { return nil }
            return arc[m]
        }
        public func has(_ id: String) -> Bool { entry(id) != nil }
        /// Whether the web draws it (html() and svg() also need a library id to be in the library).
        public func draws(_ id: String) -> Bool { has(id) && (id.hasPrefix("d_") || lib[id] != nil) }

        // MARK: which figure a name gets (PM.idFor)

        static let tags = try! NSRegularExpression(pattern: "<[^>]*>")
        static let ruleSkip = try! NSRegularExpression(pattern: "—|skipping|handstand|incline|machine|seated calf|donkey|cable")
        static func test(_ re: NSRegularExpression, _ s: String) -> Bool {
            re.firstMatch(in: s, range: NSRange(s.startIndex..., in: s)) != nil
        }
        /// guessTagsFromLibrary's normalising.
        static func norm(_ t: String) -> String {
            var s = t.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
            s = s.replacingOccurrences(of: "[\u{2010}-\u{2015}\\-]", with: " ", options: .regularExpression)
            s = s.replacingOccurrences(of: "[\u{2018}\u{2019}'()\\[\\],.]", with: "", options: .regularExpression)
            s = s.replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            return s
        }
        /// The longest library alias inside the name, the first in library order on a tie.
        func guess(_ name: String) -> String? {
            let n = Tables.norm(name)
            var best: String?, bestLen = 0
            for (a, id) in aliasNorm where a.count > bestLen && n.contains(a) { bestLen = a.count; best = id }
            return best
        }
        func fixId(_ name: String) -> String?? {
            let n = name.lowercased()
            for (re, t) in nameFix where Tables.test(re, n) {
                guard let t, has(t), t.hasPrefix("d_") || lib[t] != nil else { return .some(nil) }
                return .some(t)
            }
            return nil
        }
        func ruleId(_ name: String) -> String? {
            let n = name.lowercased()
            if Tables.test(Tables.ruleSkip, n) { return nil }
            for (re, t) in rules where Tables.test(re, n) && arc[t] != nil { return "d_" + t }
            return nil
        }
        /// PM.idFor: the figure for a lift's or a drill's words (tags dropped), or nil. A name the
        /// rules say has no true figure gets none, never a near miss.
        public func idFor(_ raw: String?) -> String? {
            guard let raw, !raw.isEmpty else { return nil }
            let ns = raw as NSString
            let name = Tables.tags.stringByReplacingMatches(in: raw, range: NSRange(location: 0, length: ns.length), withTemplate: "")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            lock.lock(); defer { lock.unlock() }
            if let c = cache[name] { return c }
            let out: String?
            if let fx = fixId(name) { out = fx }
            else if let g = guess(name), has(g) { out = g }
            else { out = ruleId(name) }
            cache[name] = out
            return out
        }
        /// The figure a name shows, if it has one the web would draw.
        public func figure(for name: String?) -> String? { idFor(name).flatMap { draws($0) ? $0 : nil } }
    }

    /// The bundled tables (spec/figures.json), set once by the app at launch.
    public static var shared: Tables?

    // MARK: motion

    /// One sweep of the move takes 3.4 s, out and back; the ends hold a moment (the first and last
    /// 12% of each sweep), the middle eases in and out.
    public static let sweep = 3.4
    public static func ease(_ x: Double) -> Double { x < 0.5 ? 2 * x * x : 1 - pow(-2 * x + 2, 2) / 2 }
    /// kAt(t, off): where in its move a figure is at t seconds (off staggers figures on one screen).
    public static func k(at t: Double, offset: Double = 0) -> Double {
        let c = (t + offset).truncatingRemainder(dividingBy: sweep * 2) / sweep
        let k = c < 1 ? c : 2 - c
        return ease(min(1, max(0, (k - 0.12) / 0.76)))
    }
    /// Where a loop is t seconds after it began, played at `speed` (0.5: half speed): k, and whether
    /// the figure is on its way back. A screen that shows where in the rep a figure is (a track, the
    /// cue for this part) works it out with this from the same start time the figure was given.
    public static func loop(at t: Double, speed: Double = 1) -> (k: Double, returning: Bool) {
        let x = max(0, t) * speed
        return (k(at: x), x.truncatingRemainder(dividingBy: sweep * 2) >= sweep)
    }
    /// The time into a loop at which a figure going out (or coming back) is at k: where to start
    /// the clock from so that play carries on from a place chosen by hand.
    public static func time(forK k: Double, returning: Bool = false) -> Double {
        let e = min(1, max(0, k)), x = e < 0.5 ? (e / 2).squareRoot() : 1 - ((1 - e) / 2).squareRoot()
        let c = 0.12 + 0.76 * x
        return (returning ? 2 - c : c) * sweep
    }
    /// The web redraws a moving figure at most every 66 ms.
    public static let frame = 0.066
}

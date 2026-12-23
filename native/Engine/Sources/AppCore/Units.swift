import Foundation
import Engine
import StoreCore

/* Units: kg or lb, km or miles (settings:units {w, d}). A display and input layer only, as the
   old app's (the UNITS block in index.html): everything is stored, compared and worked out in kg
   and km, so no history changes and the engine never knows. Every screen goes through this one
   type to show or read a weight or a distance:
     Numbers  weight(kg) "135 lb", distance(km) "3.1 mi", pace(seconds per km) "8:51/mi"; in lb and
              miles a number shows to 0.1 (unitRound), 1,000 lb and over as a whole number.
     Text     text(s) rewrites a line the models wrote in kg and km: "107.5 kg" → "237 lb",
              "5:30/km" → "8:51/mi", "10 km" → "6.2 mi", "1.6 g/kg" → "0.73 g/lb", "(km)" →
              "(miles)", a lone "kg" or "km" label. In kg and km it gives back what it was given.
     Input    kg(fromInput:) and km(fromInput:) read what was typed or dialed in your unit and give
              back kg or km, to 0.001 (so 135 lb comes back as 135); a field left as it was shown
              gives back exactly what it was set from.
     Lifts    in lb a planned weight is put on the nearest 5 lb (2.5 under 10 lb), a bar is 45 lb
              and the plates are 45, 35, 25, 10, 5 and 2.5; the weight wheel turns by 5 lb. */
public struct Units: Equatable, Sendable {
    public static let kgPerLb = 0.45359237, kmPerMi = 1.609344

    public var lb: Bool
    public var mi: Bool
    public init(lb: Bool = false, mi: Bool = false) { self.lb = lb; self.mi = mi }
    public static let metric = Units()
    /// settings:units as Settings writes it: anything but "lb" is kg, anything but "mi" is km.
    public init(_ records: RecordBag) {
        let u = records.object("settings:units")
        self.init(lb: u?.string("w") == "lb", mi: u?.string("d") == "mi")
    }
    public var isMetric: Bool { !lb && !mi }

    // MARK: labels

    /// "kg" or "lb".
    public var w: String { lb ? "lb" : "kg" }
    /// "km" or "mi".
    public var d: String { mi ? "mi" : "km" }
    /// "/km" or "/mi".
    public var perD: String { "/" + d }
    /// "kilograms" or "pounds", for VoiceOver.
    public var wSpoken: String { lb ? "pounds" : "kilograms" }
    /// "kilometres" or "miles", for VoiceOver.
    public var dSpoken: String { mi ? "miles" : "kilometres" }

    // MARK: numbers

    /// unitRound: to 0.1, without a trailing ".0".
    public static func round1(_ v: Double) -> String { JS.str(JS.round(v * 10) / 10) }
    static func round3(_ v: Double) -> Double { JS.round(v * 1000) / 1000 }

    public func shownWeight(_ kg: Double) -> Double { lb ? kg / Self.kgPerLb : kg }
    public func shownDistance(_ km: Double) -> Double { mi ? km / Self.kmPerMi : km }
    /// A weight in your unit back to kg (to 0.001 in lb).
    public func kg(_ shown: Double) -> Double { lb ? Self.round3(shown * Self.kgPerLb) : shown }
    /// A distance in your unit back to km (to 0.001 in miles).
    public func km(_ shown: Double) -> Double { mi ? Self.round3(shown * Self.kmPerMi) : shown }

    /// A weight's number as a box or a field shows it: kg as stored (to 0.01), lb to 0.1.
    public func weightNumber(_ kg: Double) -> String {
        if !lb { return JS.str(JS.round(kg * 100) / 100) }
        let v = shownWeight(kg)
        return abs(v) >= 1000 ? groupedNumber(JS.round(v)) : Self.round1(v)
    }
    /// "135 lb", "100 kg".
    public func weight(_ kg: Double) -> String { weightNumber(kg) + " " + w }
    /// A distance's number: km as stored (to 0.01), miles to 0.1.
    public func distanceNumber(_ km: Double) -> String {
        mi ? Self.round1(shownDistance(km)) : JS.str(JS.round(km * 100) / 100)
    }
    /// "3.1 mi", "5 km".
    public func distance(_ km: Double) -> String { distanceNumber(km) + " " + d }
    /// Seconds per km as your pace's seconds (per km or per mile).
    public func paceSeconds(perKm s: Double) -> Double { mi ? JS.round(s * Self.kmPerMi) : s }
    /// "5:30/km", "8:51/mi"; nil without both.
    public func pace(km: Double?, minutes: Double?) -> String? {
        guard let km, km > 0, let minutes, minutes > 0 else { return nil }
        let t = Whole.int(paceSeconds(perKm: JS.round(minutes / km * 60)))
        return "\(t / 60):" + String(format: "%02d", t % 60) + perD
    }

    // MARK: input

    static func parse(_ s: String) -> Double? {
        plainDecimal(s.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: "."))
    }
    /// What was typed or dialed in your unit, as kg. A field still showing what it was set from
    /// (`was`) gives back `was` itself, so opening and closing it changes nothing.
    public func kg(fromInput s: String, was: Double? = nil) -> Double? {
        let t = s.trimmingCharacters(in: .whitespaces)
        if let was, t == weightNumber(was) { return was }
        return Self.parse(t).map { kg($0) }
    }
    /// What was typed or dialed in your unit, as km (as kg(fromInput:)).
    public func km(fromInput s: String, was: Double? = nil) -> Double? {
        let t = s.trimmingCharacters(in: .whitespaces)
        if let was, t == distanceNumber(was) { return was }
        return Self.parse(t).map { km($0) }
    }

    // MARK: lifting

    /// A planned weight on a weight you can load: as it is in kg; in lb the nearest 5 lb (2.5 lb
    /// under 10), never nothing for something.
    public func liftKg(_ kg: Double) -> Double {
        guard lb, kg > 0 else { return kg }
        let v = shownWeight(kg)
        let step = v < 10 ? 2.5 : 5
        return self.kg(Swift.max(2.5, (v / step).rounded() * step))
    }
    /// The plate jump as it reads: "2.5 kg"; in lb 5 lb (10 lb on home plates).
    public func jump(_ kgJump: Double) -> String { lb ? (kgJump >= 5 ? "10 lb" : "5 lb") : JS.str(kgJump) + " kg" }
    /// The plate jump in kg for the next session: in lb, 5 lb (10 on home plates).
    public func jumpKg(_ kgJump: Double) -> Double { lb ? (kgJump >= 5 ? 10 : 5) * Self.kgPerLb : kgJump }

    /// "20 kg bar + 25 + 15 + 2.5 each side" for a barbell weight; in lb "45 lb bar + 45 + 25
    /// each side". `minPlate` is in kg (the smallest plate the jump allows). Nil when they can't make it.
    public func plates(_ kg: Double, minPlate: Double) -> String? {
        let bar = lb ? 45.0 : 20.0, total = lb ? (shownWeight(kg) * 2).rounded() / 2 : kg
        let set: [Double] = lb ? [45, 35, 25, 10, 5, 2.5] : [25, 20, 15, 10, 5, 2.5, 1.25]
        let least = lb ? (minPlate >= 2.5 ? 5 : 2.5) : minPlate
        var side = (total - bar) / 2, out: [String] = []
        if side > 0 { for p in set where p >= least { while side >= p - 1e-9 { out.append(JS.str(p)); side -= p } } }
        // Plates that do not add up to the weight say nothing.
        if side > 0.001 { return nil }
        return out.isEmpty ? (total > 0 && total <= bar ? "Bar only" : nil) : "\(JS.str(bar)) \(w) bar + " + out.joined(separator: " + ") + " each side"
    }

    /// The weight wheel for a lift whose sets weigh `weightsKg`: by the plate jump in kg; in lb by
    /// 5 lb (finer when a set is between). Its values are in your unit.
    public func liftWheel(weightsKg: [Double], plateJump: Double) -> Wheel {
        let shown = weightsKg.map { lb ? (Double(weightNumber($0).replacingOccurrences(of: ",", with: "")) ?? 0) : $0 }
        func fits(_ step: Double) -> Bool { shown.allSatisfy { abs(($0 / step).rounded() * step - $0) < 0.001 } }
        var jump: Double
        if lb {
            let steps: [Double] = plateJump >= 5 ? [10, 5, 2.5, 1, 0.5, 0.1] : [5, 2.5, 1, 0.5, 0.1]
            jump = steps.first(where: fits) ?? 0.1
        } else {
            jump = plateJump > 0 ? plateJump : 2.5
            // A weight the plates can't make (33.75 on 2.5 jumps) gets a finer wheel, so opening
            // the wheel never moves it.
            if !fits(jump) { jump = fits(1.25) ? 1.25 : fits(0.5) ? 0.5 : 0.25 }
        }
        let top = shown.max() ?? 0
        let maxV = Swift.max(lb ? 450 : 200, (top * 2 / jump).rounded(.up) * jump)
        return Wheel(title: lb ? "Lb" : "Kg", min: 0, max: maxV, step: jump, decimals: jump == jump.rounded() ? 0 : 2, unit: w)
    }
    /// The run's distance wheel: 0–60 km by 0.1, or 0–40 miles by 0.1.
    public var distanceWheel: Wheel { mi ? Wheel(title: "Distance", min: 0, max: 40, step: 0.1, decimals: 2, unit: "mi") : Wheel.distance }

    // MARK: text

    /// A line written in kg and km, in your units (the old app's rewrite). Kg and km: unchanged.
    public func text(_ s: String) -> String {
        if isMetric || s.isEmpty { return s }
        var t = s
        let lone = t.trimmingCharacters(in: .whitespaces)
        if mi, lone == "km" || lone == "KM" || lone == "Km" { return t.replacingOccurrences(of: lone, with: lone == "KM" ? "MI" : lone == "Km" ? "Mi" : "mi") }
        if lb, lone == "kg" || lone == "KG" || lone == "Kg" { return t.replacingOccurrences(of: lone, with: lone == "KG" ? "LB" : lone == "Kg" ? "Lb" : "lb") }
        if mi && t.range(of: "km", options: .caseInsensitive) != nil {
            // Paces: "5:30/km", "5:30 /km", "6 min/km".
            t = Self.sub(t, #"(\d+):(\d{2})(\s?)/\s?km\b"#) { g in
                let s = Whole.int(JS.round((Double(g[1])! * 60 + Double(g[2])!) * Self.kmPerMi))
                return "\(s / 60):" + String(format: "%02d", s % 60) + g[3] + "/mi"
            }
            t = Self.sub(t, #"(\d+(?:\.\d+)?)(\s?)min/km\b"#) { g in Self.round1(Double(g[1])! * Self.kmPerMi) + g[2] + "min/mi" }
            // A range, "5–10 km", then a distance, "10 km", "3km" (not km/h).
            t = Self.sub(t, #"(\d+(?:\.\d+)?)(\s?[\x{2013}-]\s?)(\d+(?:\.\d+)?)(\s?)km\b(?!/h)"#) { g in
                Self.round1(Double(g[1])! / Self.kmPerMi) + g[2] + Self.round1(Double(g[3])! / Self.kmPerMi) + g[4] + "mi"
            }
            t = Self.sub(t, #"(\d+(?:\.\d+)?)(\s?)km\b(?!/h)"#) { g in Self.round1(Double(g[1])! / Self.kmPerMi) + g[2] + "mi" }
            t = t.replacingOccurrences(of: "(km)", with: "(miles)")
            t = Self.sub(t, #"/km\b"#) { _ in "/mi" }
            t = Self.sub(t, #"\bkm a week\b"#) { _ in "mi a week" }
            t = Self.sub(t, #"\bkilometres?\b"#) { g in g[0].hasSuffix("s") ? "miles" : "mile" }
        }
        if lb && t.range(of: "kg", options: .caseInsensitive) != nil {
            // Per kg of body weight: "1.6 g/kg" → "0.73 g/lb".
            t = Self.sub(t, #"(\d+(?:\.\d+)?)(\s?)g/kg\b"#) { g in
                let v = Double(g[1])! * Self.kgPerLb
                return (v < 1 ? JS.str(JS.round(v * 100) / 100) : Self.round1(v)) + g[2] + "g/lb"
            }
            func lbText(_ a: String) -> String {
                let v = Double(a.replacingOccurrences(of: ",", with: ""))! / Self.kgPerLb
                return v >= 1000 ? groupedNumber(JS.round(v)) : Self.round1(v)
            }
            t = Self.sub(t, #"(\d+(?:\.\d+)?)(\s?[\x{2013}-]\s?)(\d+(?:\.\d+)?)(\s?)kg\b"#) { g in lbText(g[1]) + g[2] + lbText(g[3]) + g[4] + "lb" }
            t = Self.sub(t, #"(\d{1,3}(?:,\d{3})+|\d+(?:\.\d+)?)(\s?)kg\b"#) { g in lbText(g[1]) + g[2] + "lb" }
            t = t.replacingOccurrences(of: "(kg)", with: "(lb)")
            t = Self.sub(t, #"\bKg moved\b"#) { _ in "Lb moved" }
            t = Self.sub(t, #"\bkg moved\b"#) { _ in "lb moved" }
            t = Self.sub(t, #"/kg\b"#) { _ in "/lb" }
            t = Self.sub(t, #"\bkilograms?\b"#) { g in g[0].hasSuffix("s") ? "pounds" : "pound" }
        }
        return t
    }

    /// Each match of `pattern` in `s` replaced by `f` of its groups (0 the whole match).
    static func sub(_ s: String, _ pattern: String, _ f: ([String]) -> String) -> String {
        guard let re = try? NSRegularExpression(pattern: pattern) else { return s }
        let ns = s as NSString
        var out = "", at = 0
        for m in re.matches(in: s, range: NSRange(location: 0, length: ns.length)) {
            out += ns.substring(with: NSRange(location: at, length: m.range.location - at))
            let groups = (0..<m.numberOfRanges).map { i -> String in
                let r = m.range(at: i)
                return r.location == NSNotFound ? "" : ns.substring(with: r)
            }
            out += f(groups)
            at = m.range.location + m.range.length
        }
        out += ns.substring(from: at)
        return out
    }
}

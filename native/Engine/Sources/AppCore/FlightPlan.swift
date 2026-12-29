import Foundation
import Engine
import StoreCore

/* A SLEEP PLAN FOR A FLIGHT (Recover › Sleep › "Flying soon?"). You pick where you are flying to
   (a time zone, from the phone's own list: no network) and the day you leave. The plan is worked
   out, never typed:

   - The difference is the destination's clock less home's on the day you leave, the short way
     round the world (more than 12 hours one way is fewer the other; exactly 12 counts as west).
     West is negative: the clock there is behind, so you go to bed later.
   - Under 3 hours apart needs no plan, and says so.
   - For up to 4 nights before you leave, bedtime moves an hour a night toward the destination
     (later flying west, earlier flying east), never past the whole difference.
   - Six hours or more apart the flight is taken as overnight: "Sleep on board" on the day you
     leave, dark from when it is your bedtime at the destination, and you land the next day.
     Closer than that you land the same day.
   - On the day you land: your usual bedtime, on the destination's clock.
   - Light: bright evenings before flying west, morning light before flying east, morning light
     once there.
   - The plan ends itself the day after you land.

   Kept as settings:flightPlan {zone, home, depart, made}. Nothing leaves the phone. */
public struct FlightPlan: Equatable {
    public static let key = "settings:flightPlan"
    public static let minHours = 3.0, maxNights = 4, overnightHours = 6.0, usualBed = "22:30", maxAheadDays = 60

    public struct Stored: Equatable {
        public var zone: String, home: String, depart: String, made: String
        public init(zone: String, home: String, depart: String, made: String) { self.zone = zone; self.home = home; self.depart = depart; self.made = made }
    }
    public enum Kind: String { case before, fly, arrive }
    public struct Night: Equatable {
        public var date: String
        /// "Tonight", "Thu", "Fri · fly", "Sat · London".
        public var label: String
        /// "23:30", or "Sleep on board".
        public var bed: String
        /// "Bright evening", "Morning light", "Dark after 08:00".
        public var light: String
        public var kind: Kind
    }

    public let stored: Stored
    /// Destination less home, in hours, the short way round. Negative flying west.
    public let hours: Double
    public let from: String, to: String
    /// False under three hours apart: no plan needed.
    public let needed: Bool
    /// The day you land, and every night of the plan (all of them, past ones too).
    public let arrive: String
    public let nights: [Night]
    let today: String

    // MARK: stored

    public static func stored(_ r: RecordBag) -> Stored? {
        guard let o = r.object(key), let z = o.string("zone"), TimeZone(identifier: z) != nil, let h = o.string("home"), TimeZone(identifier: h) != nil,
              let d = o.string("depart"), Day.number(d) != nil else { return nil }
        return Stored(zone: z, home: h, depart: d, made: o.string("made").flatMap { Day.number($0) != nil ? $0 : nil } ?? d)
    }
    public static func save(zone: String, depart: String, day: AppDay) -> RecordWrite {
        (key, .object(JSONObject([("zone", .string(zone)), ("home", .string(day.timeZone.identifier)), ("depart", .string(depart)), ("made", .string(day.today))])))
    }
    public static let remove: RecordWrite = (key, nil)

    /// The plan on record while it is still running: from the day it was made to the day you land.
    public static func active(_ r: RecordBag, day: AppDay, usualBed: String?) -> FlightPlan? {
        guard let s = stored(r) else { return nil }
        let p = FlightPlan(s, today: day.today, usualBed: usualBed)
        return p.needed && day.today <= p.arrive ? p : nil
    }
    /// Tonight's bedtime by the plan running, if there is one: from your usual one, the same everywhere it is shown.
    public static func tonight(_ r: RecordBag, day: AppDay, otherwise bed: String?) -> String? {
        active(r, day: day, usualBed: RecoverScreen.timing(r, day: day)?.bed ?? bed)?.tonightBed
    }
    /// A plan on record that has run out (the day after you land, or later): the app clears it.
    public static func expired(_ r: RecordBag, day: AppDay) -> Bool {
        guard r[key] != nil else { return false }
        guard let s = stored(r) else { return true }
        return day.today > FlightPlan(s, today: day.today, usualBed: nil).arrive
    }

    // MARK: the plan

    /// Destination less home in hours on a day, the short way round.
    public static func difference(home: String, zone: String, on date: String) -> Double {
        guard let h = TimeZone(identifier: home), let z = TimeZone(identifier: zone), let n = Day.number(date) else { return 0 }
        let noon = Date(timeIntervalSince1970: Double(n) * 86400 + 43200)
        // The short way round, as jet lag has it (Signal.shortWay); exactly half way round counts as west.
        let d = Signal.shortWay(Double(z.secondsFromGMT(for: noon) - h.secondsFromGMT(for: noon)) / 3600)
        return d == 12 ? -12 : d
    }

    /// Days the date line adds to the landing: a day more going west over it (Los Angeles to Sydney), a day less
    /// going east (you land on the date you left, or near it).
    static func dateLine(home: String, zone: String, on date: String) -> Int {
        guard let h = TimeZone(identifier: home), let z = TimeZone(identifier: zone), let n = Day.number(date) else { return 0 }
        let noon = Date(timeIntervalSince1970: Double(n) * 86400 + 43200)
        let raw = Double(z.secondsFromGMT(for: noon) - h.secondsFromGMT(for: noon)) / 3600
        return Whole.int(((raw - Signal.shortWay(raw)) / 24).rounded())
    }

    public init(_ s: Stored, today: String, usualBed: String?) {
        stored = s; self.today = today
        hours = Self.difference(home: s.home, zone: s.zone, on: s.depart)
        from = Self.city(s.home); to = Self.city(s.zone)
        needed = abs(hours) >= Self.minHours
        let line = Self.dateLine(home: s.home, zone: s.zone, on: s.depart)
        let overnight = abs(hours) >= Self.overnightHours || line != 0
        arrive = Day.shift(s.depart, (overnight ? 1 : 0) + line)
        let base = MorningCheckIn.minutes(usualBed) ?? MorningCheckIn.minutes(Self.usualBed)!
        let west = hours < 0, cue = west ? "Bright evening" : "Morning light"
        func name(_ d: String, _ tail: String? = nil) -> String {
            let w = ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"][Day.weekdayMon0(d)]
            return (d == today ? (tail == "fly" ? "Today" : "Tonight") : w) + (tail.map { " \u{00B7} " + $0 } ?? "")
        }
        var out: [Night] = []
        guard needed else { nights = []; return }
        let n = max(0, min(Self.maxNights, Day.between(s.made, s.depart)))
        for i in 0..<n {
            let d = Day.shift(s.depart, i - n)
            // An hour a night, never past the whole difference.
            let moved = Whole.int((min(Double(i + 1), abs(hours)) * 60).rounded()) * (west ? 1 : -1)
            out.append(Night(date: d, label: name(d), bed: MorningCheckIn.clock(base + moved), light: cue, kind: .before))
        }
        if overnight {
            // Dark from when it is your bedtime where you are going, on the clock you leave by.
            let there = ((base - Whole.int((hours * 60).rounded())) % 1440 + 1440) % 1440
            out.append(Night(date: s.depart, label: name(s.depart, "fly"), bed: "Sleep on board", light: "Dark after " + MorningCheckIn.clock(there / 60 * 60), kind: .fly))
        }
        out.append(Night(date: arrive, label: name(arrive, to), bed: MorningCheckIn.clock(base), light: "Morning light", kind: .arrive))
        nights = out
    }

    /// The nights still to come, today's first.
    public var rows: [Night] { nights.filter { $0.date >= today } }
    /// Tonight's bedtime when the plan gives one as a time ("Remind me" uses it).
    public var tonightBed: String? { nights.first { $0.date == today && $0.kind != .fly }?.bed }

    // MARK: words

    /// "−10 h", "+5.5 h".
    public var figure: String { Self.figure(hours) }
    public static func figure(_ h: Double) -> String { (h < 0 ? "\u{2212}" : "+") + JS.str(abs(h)) + " h" }
    public var label: String { "Flight \u{00B7} \(from) to \(to)" }
    /// Under the figure: "Four days to shift. Start tonight."
    public var line: String {
        guard needed else { return Self.noPlan }
        let before = nights.filter { $0.kind == .before && $0.date >= today }
        let word = ["", "One", "Two", "Three", "Four"]
        if let first = before.first {
            let n = before.count, count = "\(word[min(n, 4)]) \(n == 1 ? "day" : "days") to shift."
            if first.date > today { return count + " Starts \(Self.dayName(first.date))." }
            return count + (first.date == nights.first?.date ? " Start tonight." : n == 1 ? " Bed at \(first.bed)." : " Bed at \(first.bed) tonight.")
        }
        if let fly = nights.first(where: { $0.kind == .fly }), today <= fly.date {
            return today == fly.date ? "You fly today. Sleep on board when it is night there." : "You fly \(Self.dayName(fly.date))."
        }
        let a = nights.last!
        return today == a.date ? "You have landed. Bed at \(a.bed) tonight." : "You land \(Self.dayName(a.date)). Bed at \(a.bed) there."
    }
    public static let noPlan = "Under 3 hours apart. No plan needed."
    /// The whole plan in a sentence, for VoiceOver.
    public var spoken: String { ([label, figure.replacingOccurrences(of: "\u{2212}", with: "minus ").replacingOccurrences(of: " h", with: " hours")] + rows.map { "\($0.label): \($0.bed), \($0.light)" }).joined(separator: ". ") + "." }
    static func dayName(_ d: String) -> String { ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"][Day.weekdayMon0(d)] }

    // MARK: places

    /// "Europe/London" is London; "America/Argentina/Buenos_Aires" is Buenos Aires.
    public static func city(_ id: String) -> String {
        (id.split(separator: "/").last.map(String.init) ?? id).replacingOccurrences(of: "_", with: " ")
    }
    public struct Zone: Equatable, Identifiable {
        public var id: String
        public var city: String
        /// "Europe · −9 h": its region and how far it is from home on that day.
        public var sub: String
    }
    /// The phone's own zones whose city or region has the typed letters; a city that starts with
    /// them first. Nothing typed: none (there is no default place).
    public static func zones(matching typed: String, home: String, on date: String, limit: Int = 6, all: [String] = TimeZone.knownTimeZoneIdentifiers) -> [Zone] {
        let q = typed.trimmingCharacters(in: .whitespaces).lowercased()
        guard !q.isEmpty else { return [] }
        let hit = all.filter { $0.contains("/") && $0 != home }.compactMap { id -> (rank: Int, z: Zone)? in
            let c = city(id), cl = c.lowercased()
            let rank = cl.hasPrefix(q) ? 0 : cl.contains(q) ? 1 : id.lowercased().replacingOccurrences(of: "_", with: " ").contains(q) ? 2 : -1
            guard rank >= 0 else { return nil }
            let region = id.split(separator: "/").first.map(String.init) ?? ""
            return (rank, Zone(id: id, city: c, sub: region + " \u{00B7} " + figure(difference(home: home, zone: id, on: date))))
        }
        return hit.sorted { ($0.rank, $0.z.city) < ($1.rank, $1.z.city) }.prefix(limit).map(\.z)
    }

    /// What the sheet shows before saving: the difference and the line, or why not.
    public static func preview(zone: String?, depart: String, day: AppDay, usualBed: String?) -> (figure: String, line: String, ok: Bool) {
        guard let zone, TimeZone(identifier: zone) != nil else { return ("", "Type where you are flying to.", false) }
        guard depart >= day.today, Day.between(day.today, depart) <= maxAheadDays else { return ("", "Pick a day in the next \(maxAheadDays) days.", false) }
        let p = FlightPlan(Stored(zone: zone, home: day.timeZone.identifier, depart: depart, made: day.today), today: day.today, usualBed: usualBed)
        return (p.figure, p.needed ? p.line : noPlan, p.needed)
    }
}

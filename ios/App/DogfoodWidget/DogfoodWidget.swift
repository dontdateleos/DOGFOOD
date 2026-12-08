import WidgetKit
import SwiftUI

/*
 THE CHARGE, ON THE LOCK SCREEN AND THE HOME SCREEN.

 The app works the number out (Charge: the morning readiness less what the day has spent) and
 hands it here through the shared App Group, by WidgetBridgePlugin, each time it changes. This
 file only draws what it is given, so it can never disagree with the app. Charge only ever
 falls through the day and refills overnight, so a widget showing the last number the app
 worked out is at worst a little optimistic, and it says when that was.

 Tapping it opens the app: at today's session if one is still to do (dogfood://session),
 otherwise at Today (dogfood://today).
*/
let dogfoodAppGroup = "group.com.touringgroup.dogfood"

struct ChargeSnapshot: Codable {
    var day: String?        // the app's date for this reading, yyyy-MM-dd
    var charge: Int?        // what the headline showed when it was sent
    var base: Int?          // that, before the long-day points
    var start: Int?         // what you woke with (Charge only)
    var drain: String?      // "lift −13 · run −9"; long day is added here, by the clock
    var session: String?
    var longFrom: Double?   // ms: when the long-day points start (wake + 12 h)
    var longMax: Int?
    var nextLabel: String?  // "Lift" or "Run": today's session, still to do
    var nextCost: Int?      // what it will take off, priced as a typical one of its kind
    var lastPerf: String?   // "Lift scored 71": the last session's Performance score
    var link: String?       // "session" or "today"
    var bedtime: String?    // "In bed by 22:35 for tomorrow's lift", when tomorrow is a hard day
    var bedtimeFrom: Double? // ms: from when to show it (seven in the evening)
    var updatedAt: Double?
}

/* One reading of the snapshot at a moment. The app cannot run in the background, so the clock
   part of the drain (a point an hour past twelve hours awake, up to longMax, the same sum as
   computeCharge) is carried on here, and a snapshot from another day reads as no reading at
   all: Charge refills overnight, and the number the app last saw yesterday evening is not it. */
struct ChargeReading {
    let charge: Int?
    let start: Int?
    let drain: String
    let session: String?
    let next: String?       // "Lift next → 49"
    let lastPerf: String?
    let bedtime: String?    // only once the evening has started
    let link: URL
    let updatedAt: Date?
    /* Why there is no number, in words that say which of three it is: nothing ever reached the
       widget, a reading from another day, or today's reading not in yet. */
    let empty: String

    static let dayFormat: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.calendar = Calendar(identifier: .gregorian)
        f.timeZone = .current
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    init(_ snap: ChargeSnapshot?, at date: Date, unreadable: Bool = false) {
        let sameDay = snap?.day == ChargeReading.dayFormat.string(from: date)
        empty = unreadable ? "Can't read Dogfood"
            : snap == nil ? "Nothing from Dogfood yet"
            : !sameDay ? "Open Dogfood for today"
            : "Waiting for this morning"

        let linkHost = sameDay ? (snap?.link ?? "today") : "today"
        link = URL(string: "dogfood://\(linkHost)")!
        // The app already says "yesterday" when the last score was; a snapshot older than today
        // is too old to say anything.
        lastPerf = sameDay && !(snap?.lastPerf ?? "").isEmpty ? snap?.lastPerf : nil
        if sameDay, let b = snap?.bedtime, let from = snap?.bedtimeFrom, date.timeIntervalSince1970 * 1000 >= from {
            bedtime = b
        } else {
            bedtime = nil
        }
        guard let s = snap, let c = s.charge, sameDay else {
            charge = nil; start = nil; drain = ""; updatedAt = nil; next = nil
            // Today's session still shows before there is a reading; yesterday's does not.
            session = sameDay ? snap?.session.flatMap { $0.isEmpty ? nil : $0 } : nil
            return
        }
        var now = c
        var long = 0
        if let base = s.base, let from = s.longFrom {
            let hours = (date.timeIntervalSince1970 * 1000 - from) / 3_600_000
            long = Int(min(Double(s.longMax ?? 6), max(0, hours)).rounded())
            now = max(0, base - long)
        }
        charge = now
        start = s.start
        var parts = (s.drain ?? "").isEmpty ? [] : [s.drain!]
        if long > 0 { parts.append("long day \u{2212}\(long)") }
        drain = parts.joined(separator: " \u{00B7} ")
        session = (s.session ?? "").isEmpty ? nil : s.session
        if let label = s.nextLabel, let cost = s.nextCost, cost > 0 {
            next = "\(label) next \u{2192} \(max(0, now - cost))"
        } else {
            next = nil
        }
        updatedAt = s.updatedAt.map { Date(timeIntervalSince1970: $0 / 1000) }
    }
}

struct ChargeEntry: TimelineEntry {
    let date: Date
    let reading: ChargeReading
}

struct ChargeProvider: TimelineProvider {
    static let sample = ChargeSnapshot(day: ChargeReading.dayFormat.string(from: Date()), charge: 72, base: 72, start: 85,
                                       drain: "lift \u{2212}13", session: "Full body", longFrom: nil, longMax: nil,
                                       nextLabel: "Run", nextCost: 11, lastPerf: "Lift scored 71", link: "session",
                                       bedtime: nil, bedtimeFrom: nil, updatedAt: nil)
    func placeholder(in context: Context) -> ChargeEntry {
        ChargeEntry(date: Date(), reading: ChargeReading(ChargeProvider.sample, at: Date()))
    }
    func getSnapshot(in context: Context, completion: @escaping (ChargeEntry) -> Void) {
        let now = Date()
        completion(ChargeEntry(date: now, reading: ChargeReading(load() ?? ChargeProvider.sample, at: now)))
    }
    /* An entry every fifteen minutes to the end of the day, so the long-day drain moves on its
       own, then one at midnight that clears it, and WidgetKit asks again after that. */
    func getTimeline(in context: Context, completion: @escaping (Timeline<ChargeEntry>) -> Void) {
        let snap = load()
        let bad = snap == nil && unreadable()
        let now = Date()
        let cal = Calendar.current
        let midnight = cal.startOfDay(for: cal.date(byAdding: .day, value: 1, to: now) ?? now.addingTimeInterval(86_400))
        var entries: [ChargeEntry] = []
        var t = now
        while t < midnight && entries.count < 96 {
            entries.append(ChargeEntry(date: t, reading: ChargeReading(snap, at: t, unreadable: bad)))
            t = t.addingTimeInterval(15 * 60)
        }
        entries.append(ChargeEntry(date: midnight, reading: ChargeReading(snap, at: midnight, unreadable: bad)))
        /* Ask again within half an hour, not at midnight: the app writes a fresh reading each time it syncs, and this makes the widget pick up whatever it has written without waiting for the day to end. */
        let soon = now.addingTimeInterval(30 * 60)
        completion(Timeline(entries: entries, policy: .after(min(soon, midnight.addingTimeInterval(60)))))
    }
    private func load() -> ChargeSnapshot? {
        guard let data = UserDefaults(suiteName: dogfoodAppGroup)?.data(forKey: "chargeSnapshot") else { return nil }
        return try? JSONDecoder().decode(ChargeSnapshot.self, from: data)
    }
    /* Data that is there but does not decode is its own message, not "nothing yet". */
    private func unreadable() -> Bool {
        guard let data = UserDefaults(suiteName: dogfoodAppGroup)?.data(forKey: "chargeSnapshot") else { return false }
        return (try? JSONDecoder().decode(ChargeSnapshot.self, from: data)) == nil
    }
}

/* THE LOOK: the app's White and Black. Paper and ink, light type, fine lines. The widget follows the
   phone's own light or dark appearance, as the app's Studio look does. */
struct DogfoodPalette {
    let paper: Color
    let ink: Color
    let dim: Color
    init(_ scheme: ColorScheme) {
        if scheme == .dark {
            paper = Color(red: 0.047, green: 0.047, blue: 0.047)
            ink = Color(red: 0.937, green: 0.925, blue: 0.894)
            dim = Color(red: 0.66, green: 0.645, blue: 0.604)
        } else {
            paper = Color(red: 0.914, green: 0.906, blue: 0.886)
            ink = Color(red: 0.067, green: 0.067, blue: 0.067)
            dim = Color(red: 0.42, green: 0.408, blue: 0.376)
        }
    }
}

extension View {
    @ViewBuilder func dogfoodBackground(_ accessory: Bool, paper: Color = Color(red: 0.914, green: 0.906, blue: 0.886)) -> some View {
        if #available(iOSApplicationExtension 17.0, *) {
            if accessory { self.containerBackground(for: .widget) { Color.clear } }
            else { self.containerBackground(for: .widget) { paper } }
        } else {
            if accessory { self } else { self.background(paper) }
        }
    }
}

/* A few fine contour rings in the top right corner, the app's map lines in miniature. */
struct ContourCorner: View {
    let ink: Color
    var body: some View {
        GeometryReader { g in
            ZStack {
                ForEach(1..<8, id: \.self) { i in
                    Circle()
                        .stroke(ink.opacity(0.5 - Double(i) * 0.05), lineWidth: 0.8)
                        .frame(width: CGFloat(i) * 30, height: CGFloat(i) * 30)
                }
            }
            .position(x: g.size.width, y: 0)
        }
        .clipped()
        .allowsHitTesting(false)
    }
}

/* A battery, filled to the charge. Drawn rather than an SF Symbol so the fill is exact rather
   than one of five steps. */
struct BatteryGlyph: View {
    let level: Int?
    var body: some View {
        HStack(spacing: 1) {
            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: 3.5).stroke(lineWidth: 1.8)
                GeometryReader { g in
                    RoundedRectangle(cornerRadius: 1.8)
                        .frame(width: max(0, (g.size.width - 5) * CGFloat(min(100, max(0, level ?? 0))) / 100))
                        .padding(2.5)
                }
            }
            .frame(width: 30, height: 15)
            RoundedRectangle(cornerRadius: 1).frame(width: 2.5, height: 6)
        }
    }
}

struct ChargeView: View {
    @Environment(\.widgetFamily) var family
    @Environment(\.colorScheme) var scheme
    let entry: ChargeEntry
    var pal: DogfoodPalette { DogfoodPalette(scheme) }

    var r: ChargeReading { entry.reading }
    var chargeText: String { r.charge.map { String($0) } ?? "\u{2013}" }
    /* With no reading today, the line under the number says what would give it one. */
    var subline: String? {
        guard r.charge != nil else { return r.empty }
        if let start = r.start {
            return r.drain.isEmpty ? "woke at \(start)" : "woke \(start) \u{00B7} \(r.drain)"
        }
        return nil
    }
    /* The third line: in the evening before a hard day, when to be asleep; otherwise what today's
       session will leave you with, or, once it is done, how it went. */
    var lastLine: String? { r.bedtime ?? r.next ?? r.lastPerf ?? r.session }

    var body: some View {
        content.widgetURL(r.link)
    }

    @ViewBuilder var content: some View {
        switch family {
        case .accessoryCircular:
            ZStack {
                AccessoryWidgetBackground()
                VStack(spacing: 3) {
                    BatteryGlyph(level: r.charge).widgetAccentable()
                    Text(chargeText).font(.system(size: 17, weight: .bold, design: .rounded))
                }
            }
            .dogfoodBackground(true)
        case .accessoryInline:
            Text(r.charge == nil ? r.empty
                 : "Charge \(chargeText)\(r.next.map { " \u{00B7} \($0)" } ?? r.session.map { " \u{00B7} \($0)" } ?? "")")
                .dogfoodBackground(true)
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 1) {
                Text("Charge \(chargeText)").font(.headline).widgetAccentable()
                if let line = subline { Text(line).font(.caption).lineLimit(1).minimumScaleFactor(0.8) }
                if let s = lastLine { Text(s).font(.caption).lineLimit(1) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .dogfoodBackground(true)
        default:
            ZStack(alignment: .topLeading) {
                ContourCorner(ink: pal.ink)
                VStack(alignment: .leading, spacing: 4) {
                    HStack(alignment: .center, spacing: 6) {
                        Text("CHARGE").font(.system(size: 10, weight: .medium)).kerning(1.6).foregroundColor(pal.dim)
                        Spacer(minLength: 0)
                        BatteryGlyph(level: r.charge).foregroundColor(pal.dim).scaleEffect(0.8)
                    }
                    Text(chargeText).font(.system(size: 56, weight: .light)).foregroundColor(pal.ink)
                    if let line = subline {
                        Text(line).font(.system(size: 12)).foregroundColor(pal.dim).lineLimit(2).minimumScaleFactor(0.8)
                    }
                    Spacer(minLength: 0)
                    if let s = lastLine {
                        Text(s).font(.system(size: 12, weight: .medium)).foregroundColor(pal.ink).lineLimit(1).minimumScaleFactor(0.8)
                    }
                    if let u = r.updatedAt {
                        Text(u, style: .time).font(.system(size: 10)).foregroundColor(pal.dim)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .padding(2)
            }
            .dogfoodBackground(false, paper: pal.paper)
        }
    }
}

struct ChargeWidget: Widget {
    let kind = "DogfoodCharge"
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: ChargeProvider()) { entry in
            ChargeView(entry: entry)
        }
        .configurationDisplayName("Charge")
        .description("What you have left to perform with today, what your next session will cost, and how the last one went.")
        .supportedFamilies([.accessoryCircular, .accessoryRectangular, .accessoryInline, .systemSmall])
    }
}

@main
struct DogfoodWidgetBundle: WidgetBundle {
    var body: some Widget {
        ChargeWidget()
        SessionLiveActivity()
    }
}

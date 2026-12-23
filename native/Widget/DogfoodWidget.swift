import WidgetKit
import SwiftUI

/*
 THE CHARGE, ON THE LOCK SCREEN AND THE HOME SCREEN.

 The app works the number out (Charge: the morning readiness less what the day has spent) and
 hands it here through the shared App Group (NativeBridge.writeWidget in the app; the current app's
 WidgetBridgePlugin wrote the same bytes), each time it changes. This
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
    var bedtime: String?    // "Bed by 22:35 for tomorrow's lift", when tomorrow is a hard day
    var bedtimeFrom: Double? // ms: from when to show it (seven in the evening)
    var updatedAt: Double?
    var sample: Bool?       // sample data is on in the app: no number, say so
    var bedAt: Double?      // minute since 1970: where the day line ends (usual bedtime)
    var line: [Double]?     // the day so far: minute since 1970, Charge, minute, Charge, …
    var off: Bool?          // Recover is switched off in the app: no Charge, today's session instead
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
    /* The day so far, ending on now (the long-day points included), and what the next session
       will take off. Empty with no reading. */
    let line: [(t: Date, v: Int)]
    let nextCost: Int?
    let bedAt: Date?
    /* Why there is no number, in words that say which of three it is: nothing ever reached the
       widget, a reading from another day, or today's reading not in yet. */
    let empty: String
    /* Recover is switched off in the app (Settings › Sections): never a Charge, today's session or the mark alone. */
    let off: Bool

    /// Made on each use, so the day follows the phone's time zone after travel.
    static var dayFormat: DateFormatter {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.calendar = Calendar(identifier: .gregorian)
        f.timeZone = .current
        f.dateFormat = "yyyy-MM-dd"
        return f
    }

    init(_ snap: ChargeSnapshot?, at date: Date, unreadable: Bool = false) {
        let sameDay = snap?.day == ChargeReading.dayFormat.string(from: date) && snap?.sample != true
        empty = unreadable ? "Can't read Uptempo"
            : snap?.sample == true ? "Sample data is on. Turn it off in Uptempo."
            : snap == nil ? "Open Uptempo to fill this in"
            : !sameDay ? "Open Uptempo for today"
            : "Fills in with last night\u{2019}s sleep"

        off = snap?.off == true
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
            charge = nil; start = nil; drain = ""; updatedAt = nil; next = nil; line = []; nextCost = nil; bedAt = nil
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
        nextCost = next == nil ? nil : s.nextCost
        bedAt = s.bedAt.map { Date(timeIntervalSince1970: $0 * 60) }
        var pts: [(t: Date, v: Int)] = []
        let raw = s.line ?? []
        var i = 0
        while i + 1 < raw.count {
            let t = Date(timeIntervalSince1970: raw[i] * 60)
            if t <= date { pts.append((t, Int(raw[i + 1]))) }
            i += 2
        }
        // The app's line ends where it last looked; the clock carries it on to now.
        if let last = pts.last, last.t < date { pts.append((date, now)) }
        else if !pts.isEmpty { pts[pts.count - 1].v = now }
        line = pts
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
                                       bedtime: nil, bedtimeFrom: nil, updatedAt: nil,
                                       bedAt: Date().timeIntervalSince1970 / 60 + 13 * 60, line: ChargeProvider.sampleLine)
    /* Made up: woke on 85 three hours ago, a lift an hour ago. */
    static var sampleLine: [Double] {
        let now = Date().timeIntervalSince1970 / 60
        return [now - 180, 85, now - 60, 83, now - 20, 72, now, 72]
    }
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

/* THE APP'S OWN CONTOUR LINES, in miniature. The same landscape the Train tab draws behind the page,
   cut down to the top right corner: eleven levels, each a few polylines. The numbers are x,y in a
   260 by 300 box, points split by spaces, lines by |, levels by ;. */
enum DogfoodArt {
    static let span: CGFloat = 260
    static let contourRaw = "6.7,0.0 5.8,8.0 4.8,16.0 4.0,22.3 3.1,28.0 1.7,36.0 0.0,43.7;41.4,0.0 41.1,8.0 40.9,16.0 40.7,24.0 40.5,32.0 40.3,40.0 40.1,48.0 40.0,54.7 39.9,60.0 39.7,68.0 39.4,76.0 39.1,84.0 38.8,92.0 38.4,100.0 37.9,108.0 37.4,116.0 36.8,124.0 36.3,132.0 36.0,136.2 35.5,144.0 35.2,152.0 35.4,160.0 36.0,165.2 37.4,172.0 40.0,178.2 43.3,184.0 46.0,188.0 49.2,192.0 52.5,196.0 56.0,200.3 60.0,205.3 64.0,210.6 67.8,216.0 70.3,220.0 72.7,224.0 76.0,230.4 78.3,236.0 80.0,242.2 80.6,248.0 80.0,252.5 76.0,259.0 72.0,261.4 64.0,263.3 56.0,263.1 48.0,261.7 41.6,260.0 36.0,257.9 31.3,256.0 24.0,252.2 20.0,249.6 16.0,246.8 12.0,243.7 7.8,240.0 4.0,236.0 0.0,231.3;66.5,0.0 66.4,8.0 66.4,16.0 66.5,24.0 66.7,32.0 67.1,40.0 67.5,48.0 68.0,55.4 68.4,60.0 69.1,68.0 69.9,76.0 70.9,84.0 72.0,92.0 72.6,96.0 74.0,104.0 75.6,112.0 76.5,116.0 78.4,124.0 80.0,129.5 81.9,136.0 84.0,142.1 86.1,148.0 88.0,152.8 91.0,160.0 92.9,164.0 96.0,170.5 98.8,176.0 100.9,180.0 104.0,185.6 107.7,192.0 110.0,196.0 112.5,200.0 116.0,205.7 120.0,212.0 122.6,216.0 125.3,220.0 128.0,224.0 132.0,229.8 136.0,235.4 139.4,240.0 142.5,244.0 145.6,248.0 148.9,252.0 152.4,256.0 156.0,260.0 160.0,264.0 164.3,268.0 169.1,272.0 174.4,276.0 180.0,279.6 184.0,282.0 188.0,284.0 196.0,287.6 200.0,289.1 208.0,291.7 212.0,292.8 220.0,294.7 228.0,296.0 232.0,296.5 240.0,297.2 248.0,297.5 256.0,297.4 264.0,296.9;87.0,0.0 87.0,8.0 87.2,16.0 87.4,24.0 87.9,32.0 88.1,36.0 88.8,44.0 89.6,52.0 90.5,60.0 91.7,68.0 92.3,72.0 93.7,80.0 95.2,88.0 96.1,92.0 98.0,100.0 100.0,107.7 101.2,112.0 103.7,120.0 105.0,124.0 107.9,132.0 109.4,136.0 112.0,142.3 114.5,148.0 116.4,152.0 120.0,159.4 122.4,164.0 124.5,168.0 128.0,174.0 131.6,180.0 134.1,184.0 136.7,188.0 140.0,192.8 144.0,198.4 148.0,203.6 151.5,208.0 154.8,212.0 158.3,216.0 161.9,220.0 165.8,224.0 169.8,228.0 174.2,232.0 178.9,236.0 184.0,240.0 188.0,242.9 192.0,245.6 196.0,248.1 203.1,252.0 208.0,254.4 212.0,256.1 220.0,259.1 224.0,260.3 232.0,262.4 240.0,263.8 244.0,264.3 252.0,264.9 260.0,265.0 264.0,264.8;105.1,0.0 105.2,8.0 105.4,16.0 105.8,24.0 106.3,32.0 107.1,40.0 108.0,47.9 108.5,52.0 109.7,60.0 111.1,68.0 112.0,72.6 113.6,80.0 115.5,88.0 116.5,92.0 118.8,100.0 120.0,104.0 122.7,112.0 124.1,116.0 127.2,124.0 128.8,128.0 132.0,135.1 134.3,140.0 136.3,144.0 140.0,151.1 142.8,156.0 145.2,160.0 148.0,164.5 152.0,170.6 155.8,176.0 158.8,180.0 162.0,184.0 165.3,188.0 168.8,192.0 172.5,196.0 176.5,200.0 180.7,204.0 185.3,208.0 190.2,212.0 195.7,216.0 200.0,218.9 204.0,221.4 208.7,224.0 216.0,227.6 220.0,229.3 227.6,232.0 232.0,233.3 240.0,235.1 245.5,236.0 252.0,236.7 260.0,236.9 264.0,236.8;121.9,0.0 122.0,8.0 122.3,16.0 122.7,24.0 123.4,32.0 124.0,37.6 124.8,44.0 126.0,52.0 127.4,60.0 128.2,64.0 129.9,72.0 131.9,80.0 133.0,84.0 135.4,92.0 136.6,96.0 139.5,104.0 141.0,108.0 144.0,115.4 146.0,120.0 148.0,124.3 151.9,132.0 154.1,136.0 156.3,140.0 160.0,146.1 163.9,152.0 166.7,156.0 169.7,160.0 172.8,164.0 176.2,168.0 180.0,172.3 184.0,176.5 188.0,180.4 192.1,184.0 196.9,188.0 202.3,192.0 208.0,195.8 212.0,198.1 216.0,200.3 224.0,204.0 228.0,205.5 235.9,208.0 240.0,209.0 248.0,210.4 256.0,211.1 264.0,211.1;138.0,0.0 138.1,8.0 138.4,16.0 139.0,24.0 139.8,32.0 140.3,36.0 141.4,44.0 142.8,52.0 144.0,58.2 145.3,64.0 147.3,72.0 148.5,76.0 150.9,84.0 152.3,88.0 155.3,96.0 156.9,100.0 160.0,107.1 162.3,112.0 164.3,116.0 168.0,122.7 171.2,128.0 173.7,132.0 176.4,136.0 180.0,140.9 184.0,146.0 188.0,150.6 192.0,154.9 196.0,158.8 200.0,162.4 204.0,165.8 208.0,168.8 212.8,172.0 219.6,176.0 224.0,178.2 228.0,180.0 236.0,182.9 240.0,184.0 248.0,185.6 256.0,186.4 264.0,186.4;154.1,0.0 154.2,8.0 154.6,16.0 155.2,24.0 156.0,31.1 156.7,36.0 158.0,44.0 159.6,52.0 160.5,56.0 162.6,64.0 164.0,68.7 166.4,76.0 168.0,80.5 171.0,88.0 172.7,92.0 176.0,98.8 178.7,104.0 181.0,108.0 184.0,113.0 188.0,118.9 191.8,124.0 195.0,128.0 198.6,132.0 202.4,136.0 206.7,140.0 211.4,144.0 216.0,147.4 220.0,150.0 224.0,152.4 231.4,156.0 236.0,157.8 243.4,160.0 248.0,161.0 256.0,161.9 264.0,161.9;170.7,0.0 170.8,8.0 171.3,16.0 172.0,23.7 172.5,28.0 173.8,36.0 175.4,44.0 176.3,48.0 178.5,56.0 180.0,60.9 182.5,68.0 184.0,72.0 187.6,80.0 189.5,84.0 192.0,88.7 196.0,95.4 199.1,100.0 202.1,104.0 205.3,108.0 208.8,112.0 212.8,116.0 217.3,120.0 222.5,124.0 228.0,127.6 232.0,129.7 237.0,132.0 244.0,134.4 251.5,136.0 256.0,136.5 264.0,136.5;188.8,0.0 189.0,8.0 189.6,16.0 190.6,24.0 191.9,32.0 192.8,36.0 194.9,44.0 196.1,48.0 198.9,56.0 200.6,60.0 204.0,67.2 206.6,72.0 209.0,76.0 212.0,80.4 216.0,85.6 220.0,90.1 224.0,93.9 228.0,97.3 232.0,100.1 239.0,104.0 244.0,106.1 251.1,108.0 256.0,108.7 264.0,108.7;210.8,0.0 211.1,8.0 211.9,16.0 212.6,20.0 214.3,28.0 216.0,33.7 218.3,40.0 220.1,44.0 224.0,51.3 227.1,56.0 230.3,60.0 234.1,64.0 238.9,68.0 244.0,71.2 248.0,73.0 256.0,75.0 264.0,75.0"
    static func polylines(_ raw: String) -> [[CGPoint]] {
        raw.split(separator: "|").map { line in
            line.split(separator: " ").compactMap { pair -> CGPoint? in
                let v = pair.split(separator: ",")
                guard v.count == 2, let x = Double(v[0]), let y = Double(v[1]) else { return nil }
                return CGPoint(x: x, y: y)
            }
        }
    }
    static let levels: [[[CGPoint]]] = contourRaw.split(separator: ";").map { polylines(String($0)) }
}

struct ContourCorner: View {
    let ink: Color
    var body: some View {
        GeometryReader { g in
            let k = g.size.width / DogfoodArt.span
            Path { path in
                for level in DogfoodArt.levels {
                    for line in level {
                        guard let first = line.first else { continue }
                        path.move(to: CGPoint(x: first.x * k + g.size.width - DogfoodArt.span * k, y: first.y * k))
                        for pt in line.dropFirst() {
                            path.addLine(to: CGPoint(x: pt.x * k + g.size.width - DogfoodArt.span * k, y: pt.y * k))
                        }
                    }
                }
            }
            .stroke(ink.opacity(0.18), lineWidth: 0.7)
        }
        .clipped()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/* The Uptempo mark: the contour lines (ContourMarkShape, native/Shared, the app's own), fitted
   into the rect and centred, the lines never under 1.4 pt. */
struct DogfoodMark: Shape {
    func path(in rect: CGRect) -> Path { ContourMarkShape().path(in: rect) }
}

struct ChargeView: View {
    @Environment(\.widgetFamily) var family
    @Environment(\.colorScheme) var scheme
    let entry: ChargeEntry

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
        Group { if r.off { offContent } else { content } }.widgetURL(r.link)
            // VoiceOver reads the widget as one line: "Charge 72, woke at 6:40, …".
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(spoken)
    }

    var spoken: String {
        if r.off { return r.session.map { "Today, \($0)" } ?? "Uptempo" }
        let head = r.charge == nil ? r.empty : "Charge \(chargeText)"
        return ([head] + [r.charge == nil ? nil : subline, lastLine].compactMap { $0 }).joined(separator: ", ")
    }

    @ViewBuilder var content: some View {
        switch family {
        case .accessoryCircular:
            // A ring that fills to the Charge, the number inside.
            Gauge(value: Double(r.charge ?? 0), in: 0...100) {
                Text("Charge")
            } currentValueLabel: {
                Text(chargeText).font(.system(size: 18, weight: .semibold))
            }
            .gaugeStyle(.accessoryCircularCapacity)
            .widgetAccentable()
            // On the Lock Screen: hidden while the phone is locked, where the owner has set that.
            .privacySensitive()
            .dogfoodBackground(true)
        case .accessoryInline:
            Text(r.charge == nil ? r.empty
                 : "Charge \(chargeText)\(r.next.map { " \u{00B7} \($0)" } ?? r.session.map { " \u{00B7} \($0)" } ?? "")")
                .privacySensitive()
                .dogfoodBackground(true)
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 3) {
                HStack(alignment: .firstTextBaseline) {
                    Text("Charge \(chargeText)").font(.headline).widgetAccentable()
                    Spacer(minLength: 4)
                    if let st = r.start { Text("woke \(st)").font(.caption2).opacity(0.75) }
                }
                if r.charge != nil {
                    Gauge(value: Double(r.charge ?? 0), in: 0...100) { EmptyView() }
                        .gaugeStyle(.accessoryLinearCapacity)
                }
                if let s = lastLine ?? (r.charge == nil ? r.empty : nil) { Text(s).font(.caption).lineLimit(1).minimumScaleFactor(0.8) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .privacySensitive()
            .dogfoodBackground(true)
        case .systemMedium:
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(chargeText).font(.system(size: 52, weight: .ultraLight)).foregroundColor(Volt.cream)
                            .lineLimit(1).minimumScaleFactor(0.6)
                        Text(kickerText).font(.system(size: 9, weight: .medium)).kerning(1.6).foregroundColor(Volt.dim)
                    }
                    Spacer(minLength: 8)
                    VStack(alignment: .trailing, spacing: 3) {
                        DogfoodMark().fill(Volt.volt).frame(width: 18, height: 15)
                        Spacer().frame(height: 6)
                        if let s = lastLine { accentLine(s).font(.system(size: 12)).lineLimit(1).minimumScaleFactor(0.8) }
                        if r.charge != nil, !r.drain.isEmpty {
                            Text(r.drain).font(.system(size: 11)).foregroundColor(Volt.faint).lineLimit(1).minimumScaleFactor(0.8)
                        }
                    }
                }
                Spacer(minLength: 6)
                if r.charge == nil {
                    Text(r.empty).font(.system(size: 12)).foregroundColor(Volt.dim)
                } else {
                    DayLine(line: r.line, cost: r.nextCost, end: r.bedAt).frame(height: 44)
                    HStack {
                        Text(r.line.first.map { Self.clock($0.t) } ?? "").font(.system(size: 9)).foregroundColor(Volt.faint)
                        Spacer(); Text(r.bedAt.map { Self.clock($0) } ?? "bed").font(.system(size: 9)).foregroundColor(Volt.faint)
                    }
                    .padding(.top, 4)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .dogfoodBackground(false, paper: Volt.ink)
        default:
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .center) {
                    Text(chargeText).font(.system(size: 46, weight: .ultraLight)).foregroundColor(Volt.cream)
                        .lineLimit(1).minimumScaleFactor(0.6)
                    Spacer(minLength: 4)
                    DogfoodMark().fill(Volt.volt).frame(width: 17, height: 14)
                }
                Text("CHARGE").font(.system(size: 9, weight: .medium)).kerning(1.6).foregroundColor(Volt.dim).padding(.top, 2)
                Spacer(minLength: 6)
                if r.charge == nil {
                    Text(r.empty).font(.system(size: 12)).foregroundColor(Volt.dim).lineLimit(3)
                } else {
                    DayLine(line: r.line, cost: r.nextCost, end: r.bedAt).frame(height: 40)
                }
                Spacer(minLength: 6)
                if let s = lastLine { accentLine(s).font(.system(size: 11)).lineLimit(1).minimumScaleFactor(0.7) }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .dogfoodBackground(false, paper: Volt.ink)
        }
    }

    /* Recover switched off: today's session under the mark, or the mark alone (a rest day, or a
       snapshot from another day). */
    @ViewBuilder var offContent: some View {
        switch family {
        case .accessoryCircular:
            DogfoodMark().fill(Color.primary).padding(12).widgetAccentable().dogfoodBackground(true)
        case .accessoryInline:
            Text(r.session ?? "Uptempo").dogfoodBackground(true)
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 3) {
                Text(r.session == nil ? "Uptempo" : "Today").font(.headline).widgetAccentable()
                if let s = r.session { Text(s).font(.caption).lineLimit(2).minimumScaleFactor(0.8) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .dogfoodBackground(true)
        default:
            VStack(alignment: .leading, spacing: 0) {
                DogfoodMark().fill(Volt.volt).frame(width: 26, height: 22)
                Spacer(minLength: 6)
                if let s = r.session {
                    Text("TODAY").font(.system(size: 9, weight: .medium)).kerning(1.6).foregroundColor(Volt.dim)
                    Text(s).font(.system(size: 22, weight: .light)).foregroundColor(Volt.cream)
                        .lineLimit(2).minimumScaleFactor(0.6).padding(.top, 4)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .dogfoodBackground(false, paper: Volt.ink)
        }
    }

    var kickerText: String {
        guard r.charge != nil, let st = r.start else { return "CHARGE" }
        return "CHARGE \u{00B7} WOKE \(st)"
    }

    /* "Lift next → 49": the words dim, the number after the arrow in volt. */
    func accentLine(_ s: String) -> Text {
        if let range = s.range(of: "\u{2192} ") {
            return Text(s[..<range.upperBound]).foregroundColor(Volt.cream.opacity(0.7))
                + Text(s[range.upperBound...]).foregroundColor(Volt.volt)
        }
        return Text(s).foregroundColor(Volt.cream.opacity(0.7))
    }

    /// Made on each use, so the clock follows the phone's time zone after travel.
    static var clockFormat: DateFormatter {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_GB")
        f.timeZone = .current
        f.dateFormat = "HH:mm"
        return f
    }
    static func clock(_ d: Date) -> String { clockFormat.string(from: d) }
}

/* THE WIDGET'S COLOURS: the icon's volt on ink, cream for the number. The same in light and dark,
   as the icon is. */
enum Volt {
    static let volt = Color(red: 0xD8 / 255, green: 0xFA / 255, blue: 0x36 / 255)
    static let ink = Color(red: 0x0A / 255, green: 0x0A / 255, blue: 0x0A / 255)
    static let cream = Color(red: 0xF3 / 255, green: 0xF0 / 255, blue: 0xE8 / 255)
    static let dim = Color.white.opacity(0.5)
    static let faint = Color.white.opacity(0.4)
}

/* THE DAY LINE: Charge from waking to now, filled underneath, a dot at now, then a dotted line on
   to bedtime that drops by what the next session will cost. The day runs from waking to the usual
   bedtime the app sends (or an hour past now, if later). */
struct DayLine: View {
    let line: [(t: Date, v: Int)]
    let cost: Int?
    var end: Date? = nil

    var body: some View {
        GeometryReader { g in
            if let plot = Plot(line: line, cost: cost, end: end, size: g.size) {
                plot.fill.fill(Volt.volt.opacity(0.14))
                plot.past.stroke(Volt.volt, style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                plot.ahead.stroke(Volt.volt, style: StrokeStyle(lineWidth: 1.6, lineCap: .round, dash: [3, 4]))
                Circle().fill(Volt.volt).frame(width: 7, height: 7).position(plot.now)
            }
        }
        .accessibilityHidden(true)
    }

    /* The three paths, worked out once. */
    struct Plot {
        let past: Path, fill: Path, ahead: Path, now: CGPoint

        init?(line: [(t: Date, v: Int)], cost: Int?, end: Date?, size: CGSize) {
            guard let first = line.first, let last = line.last else { return nil }
            let t0 = first.t.timeIntervalSince1970
            let bed = end?.timeIntervalSince1970 ?? (t0 + 16 * 3600)
            let t1 = max(bed, last.t.timeIntervalSince1970 + 3600)
            let values = line.map { $0.v }
            let low = min(values.min() ?? 0, last.v - (cost ?? 0)) - 10
            let lo = Double(max(0, low))
            let hi = Double(min(100, (values.max() ?? 100) + 4))
            let w = size.width, h = size.height
            func pt(_ t: Date, _ v: Int) -> CGPoint {
                let fx = (t.timeIntervalSince1970 - t0) / (t1 - t0)
                let fy = 1 - (Double(v) - lo) / max(1, hi - lo)
                return CGPoint(x: CGFloat(fx) * w, y: CGFloat(fy) * h)
            }
            let start = pt(first.t, first.v)
            let n = pt(last.t, last.v)
            var p = Path()
            p.move(to: start)
            for item in line.dropFirst() { p.addLine(to: pt(item.t, item.v)) }
            past = p
            var f = p
            f.addLine(to: CGPoint(x: n.x, y: h))
            f.addLine(to: CGPoint(x: start.x, y: h))
            f.closeSubpath()
            fill = f
            var a = Path()
            a.move(to: n)
            if let c = cost, c > 0 {
                let afterY = pt(last.t, max(0, last.v - c)).y
                a.addLine(to: CGPoint(x: n.x + (w - n.x) * 0.5, y: n.y))
                a.addLine(to: CGPoint(x: n.x + (w - n.x) * 0.75, y: afterY))
                a.addLine(to: CGPoint(x: w, y: afterY))
            } else {
                a.addLine(to: CGPoint(x: w, y: n.y))
            }
            ahead = a
            now = n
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
        .supportedFamilies([.accessoryCircular, .accessoryRectangular, .accessoryInline, .systemSmall, .systemMedium])
    }
}

@main
struct DogfoodWidgetBundle: WidgetBundle {
    var body: some Widget {
        ChargeWidget()
        SessionLiveActivity()
    }
}

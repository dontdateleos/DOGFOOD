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
        empty = unreadable ? "Can't read Uptempo"
            : snap == nil ? "Nothing from Uptempo yet"
            : !sameDay ? "Open Uptempo for today"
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
    }
}

// contour-mark: written by tools/contour-mark.py from tools/art/uptempo-contours.json; do not edit by hand.
/* The Uptempo mark: the owner's contour lines (the app icon), four centrelines in a 1024 box
   stroked 34 wide, round caps and joins. Its outline, fitted into the rect and centred, the
   lines never thinner than 1.4 pt; fill it. */
struct DogfoodMark: Shape {
    static let ink = CGRect(x: 32.5, y: 62.8, width: 965.3, height: 812.4)
    static let closed = [true, true, false, false]
    static let points: [String] = [
        "496.1 559.7 496.6 566 497.7 572.1 499.5 578.2 501.8 584.1 504.8 589.7 508.3 595.1 512.3 600.2 516.8 604.9 521.7 609.2 527 613 532.6 616.5 538.5 619.5 544.6 622 550.8 624.1 557.1 625.7 563.5 626.9 569.7 627.8 575.9 628.3 582 628.5 588 628.5 594 628.4 600 628.2 606 627.8 612 627.3 618 626.7 624 625.9 630 625 636 624 642 622.9 648 621.6 654 620.3 660 618.8 666 617.2 672 615.5 678 613.8 684 611.9 690 609.9 696 607.8 702 605.6 708 603.2 714 600.8 720 598.3 726 595.6 732 592.9 738 590.1 744 587.2 750 584.1 756 581 762 577.8 768 574.4 774.1 570.8 780.1 567.1 786.3 563.2 792.4 559.1 798.5 554.8 804.7 550.3 810.8 545.6 816.8 540.7 822.7 535.5 828.4 530.2 834 524.7 839.3 519.1 844.4 513.3 849.1 507.5 853.5 501.5 857.5 495.5 861.1 489.4 864.4 483.3 867.1 477.2 869.5 471.1 871.4 465 872.8 458.9 873.7 452.7 873.9 446.5 873.6 440.2 872.6 434.1 871 427.9 868.9 422 866.1 416.1 862.8 410.5 859 405.2 854.6 400.2 849.9 395.5 844.7 391.3 839.2 387.3 833.4 383.9 827.4 380.8 821.2 378.2 815 376 808.7 374.2 802.4 372.9 796.2 371.9 790 371.2 784 370.7 778 370.5 772 370.4 766 370.5 760 370.8 754 371.2 748 371.8 742 372.4 736 373.3 730 374.3 724 375.4 718 376.7 712 378 706 379.5 700 381.2 694 382.9 688 384.7 682 386.7 676 388.8 670 391 664 393.3 658 395.7 652 398.2 646 400.9 640 403.7 634 406.6 628 409.6 622 412.8 616 416.1 609.9 419.5 603.9 423.1 597.9 426.8 591.8 430.8 585.7 435 579.6 439.3 573.6 443.9 567.5 448.6 561.5 453.6 555.6 458.7 549.7 464.1 544.1 469.5 538.5 475.1 533.2 480.9 528.2 486.7 523.4 492.6 519 498.6 514.9 504.6 511.1 510.7 507.7 516.8 504.7 522.8 502.1 528.9 499.9 535 498.1 541.1 496.9 547.3 496.2 553.5",
        "331.3 593 331.3 599 331.5 605 332 611 332.7 617 333.8 623.1 335.2 629.2 337 635.4 339.2 641.6 341.9 647.8 345 653.9 348.5 659.9 352.4 665.7 356.7 671.4 361.4 676.9 366.4 682.2 371.8 687.1 377.3 691.7 383.1 696 389.1 700 395.1 703.6 401.3 706.8 407.5 709.7 413.6 712.1 419.8 714.3 425.9 716.1 432 717.6 438 719 444 720.1 450 721 456 721.8 462 722.5 468 723 474 723.4 480 723.7 486 723.9 492 723.9 498 723.9 504 723.8 510 723.5 516 723.2 522 722.8 528 722.4 534 721.9 540 721.2 546 720.6 552 719.8 558 718.9 564 718 570 717 576 715.9 582 714.8 588 713.6 594 712.3 600 711 606 709.6 612 708.2 618 706.6 624 705.1 630 703.5 636 701.8 642 700.1 648 698.4 654 696.6 660 694.8 666 693 672 691.1 678 689.2 684 687.2 690 685.2 696 683.2 702 681.1 708 678.9 714 676.8 720 674.5 726 672.2 732 669.9 738 667.4 744 665 750 662.4 756 659.8 762 657.1 768 654.3 774 651.4 780 648.5 786 645.5 792 642.3 798 639.1 804 635.9 810 632.5 816 629 822 625.4 828 621.7 834 617.9 840 614 846.1 609.9 852.2 605.7 858.3 601.3 864.4 596.8 870.5 592.1 876.5 587.3 882.5 582.2 888.4 577 894.2 571.7 899.9 566.2 905.5 560.7 910.8 555 916 549.2 920.9 543.3 925.7 537.3 930.2 531.3 934.4 525.3 938.3 519.2 942 513.2 945.4 507.1 948.5 501.1 951.3 495 953.9 489 956.3 483 958.5 477 960.4 471 962.1 465 963.6 459 964.9 453 965.9 447 966.7 441 967.3 435 967.7 429 967.9 423 967.9 417 967.7 411 967.3 405 966.6 399 965.7 393 964.7 387 963.3 381 961.8 375 959.9 368.9 957.7 362.8 955.1 356.7 952.1 350.5 948.8 344.4 945.2 338.2 941.2 332.2 936.8 326.3 932.1 320.5 927.1 314.8 921.8 309.4 916.3 304.2 910.6 299.3 904.8 294.7 898.8 290.3 892.7 286.3 886.6 282.5 880.4 279.2 874.3 276.1 868.1 273.3 862 270.9 856 268.7 850 266.8 844 265.1 838 263.5 832 262 826 260.8 820 259.6 814 258.5 808 257.7 802 256.9 796 256.3 790 255.8 784 255.5 778 255.2 772 255.1 766 255.1 760 255.2 754 255.4 748 255.8 742 256.2 736 256.8 730 257.5 724 258.3 718 259.2 712 260.2 706 261.4 700 262.6 694 263.9 688 265.3 682 266.7 676 268.2 670 269.9 664 271.5 658 273.3 652 275.2 646 277.2 640 279.2 634 281.3 628 283.5 622 285.8 616 288.1 610 290.5 604 293 598 295.6 592 298.3 586 301 580 303.9 574 306.9 568 309.9 562 313.1 556 316.3 550 319.6 544 323 538 326.5 532 330 526 333.7 520 337.5 514 341.4 508 345.4 502 349.5 496 353.8 490 358.1 483.9 362.5 477.9 367.2 471.9 371.9 465.8 376.8 459.8 381.9 453.7 387.1 447.7 392.4 441.8 397.9 435.8 403.5 430 409.2 424.2 414.9 418.5 420.8 413 426.7 407.5 432.7 402.2 438.7 397.1 444.7 392.1 450.8 387.3 456.9 382.7 462.9 378.3 469 374.1 475 370.1 481 366.2 487 362.6 493 359.1 499 355.8 505 352.7 511 349.8 517 347.2 523 344.7 529 342.4 535 340.4 541 338.5 547 336.9 553 335.5 559 334.2 565 333.2 571 332.4 577 331.8 583 331.4 589",
        "979 212.6 973.5 207.2 968 202.2 962.3 197.6 956.6 193.2 950.8 189.2 945 185.5 939.1 182.1 933.2 179 927.3 176.1 921.3 173.4 915.2 171 909.2 168.8 903.1 166.7 897 164.9 891 163.1 885 161.4 879 159.8 873 158.4 867 157.1 861 155.9 855 154.8 849 153.8 843 152.9 837 152.1 831 151.4 825 150.8 819 150.2 813 149.8 807 149.5 801 149.3 795 149.1 789 149 783 149 777 149.1 771 149.2 765 149.4 759 149.7 753 150.1 747 150.5 741 151.1 735 151.6 729 152.3 723 152.9 717 153.7 711 154.5 705 155.3 699 156.2 693 157.1 687 158 681 159.1 675 160.2 669 161.3 663 162.5 657 163.8 651 165.2 645 166.6 639 168 633 169.5 627 171 621 172.7 615 174.4 609 176.2 603 178 597 179.9 591 181.8 585 183.8 579 185.8 573 187.9 567 190.1 561 192.3 555 194.5 549 196.9 543 199.3 537 201.8 531 204.3 525 206.9 519 209.5 513 212.2 507 215 501 217.8 495 220.7 489 223.6 483 226.6 477 229.6 471 232.7 465 235.8 459 239 453 242.3 447 245.6 441 248.9 435 252.4 429 255.8 423 259.3 417 262.9 411 266.6 405 270.3 399 274 393 277.8 387 281.7 381 285.6 375 289.6 369 293.7 363 297.8 357 302 351 306.2 345 310.5 339 314.9 333 319.3 327 323.8 321 328.4 315 333.1 309 337.8 303 342.7 297 347.5 291 352.5 284.9 357.6 278.9 362.7 272.9 368 266.9 373.3 260.9 378.7 254.9 384.2 248.9 389.9 242.9 395.5 237 401.3 231.1 407.1 225.2 412.9 219.4 418.8 213.7 424.8 208.1 430.8 202.5 436.8 197.1 442.8 191.8 448.9 186.6 454.9 181.6 461 176.6 467 171.8 473 167.1 479 162.5 485 157.9 491 153.5 497 149.3 503 145.1 509 141 515 136.9 521 133 527 129.1 533 125.3 539 121.6 545 118 551 114.5 557 111.1 563 107.8 569 104.6 575 101.5 581 98.5 587 95.7 593 93 599 90.3 605 87.8 611 85.5 617 83.2 623 81 629 78.9 635 77 641 75.2 647 73.6 653 72 659 70.6 665 69.4 671 68.2 677 67.3 683 66.5 689 65.8 695 65.3 701 64.9 707 64.7 713 64.6 719 64.8 725 65.1 731 65.7 737 66.4 743 67.4 749 68.6 755.1 70.3 761.2 72.3 767.4 74.6 773.5 77.4 779.7 80.6 785.8 84.2 791.9 88.2 797.8 92.6 803.6 97.3 809.1 102.4 814.4 107.7 819.4 113.3 824.2 119.1 828.6 125 832.6 131.1 836.3 137.3 839.6 143.5 842.5 149.7 845.1 155.8 847.4 161.9 849.3 168 851 174 852.3 180 853.5 186 854.5 192 855.4 198 856.2 204 856.8 210 857.3 216 857.7 222 858 228 858.2 234 858.2 240 858.2 246 858.1 252 857.8 258 857.6 264 857.2 270 856.8 276 856.3 282 855.8 288 855.2 294 854.5 300 853.8 306 853 312 852.2 318 851.3 324 850.4 330 849.4 336 848.5 342 847.4 348 846.4 354 845.3 360 844.1 366 842.9 372 841.7 378 840.4 384 839.1 390 837.8 396 836.5 402 835.1 408 833.7 414 832.3 420 830.8 426 829.4 432 827.9 438 826.4 444 824.9 450 823.4 456 821.9 462 820.5 468 819 474 817.5 480 816.1 486 814.6 492 813.1 498 811.6 504 810.1 510 808.6 516 807.1 522 805.6 528 804 534 802.5 540 800.9 546 799.4 552 797.8 558 796.2 564 794.6 570 793 576 791.5 582 789.9 588 788.4 594 786.9 600 785.3 606 783.8 612 782.3 618 780.7 624 779.1 630 777.5 636 775.9 642 774.3 648 772.6 654 770.9 660 769.2 666 767.5 672 765.7 678 763.9 684 762.1 690 760.3 696 758.4 702 756.5 708 754.5 714 752.6 720 750.6 726 748.6 732 746.6 738 744.5 744 742.4 750 740.2 756 738 762 735.8 768 733.5 774 731.2 780 728.8 786 726.4 792 724 798 721.5 804 718.9 810 716.3 816 713.7 822 711 828 708.3 834 705.5 840 702.6 846 699.8 852 696.8 858 693.9 864 690.8 870 687.7 876 684.6 882 681.3 888 678 894 674.8 900 671.4 906.2 668.1 912.3 664.7 918.4 661.1 924.4 657.5 930.4 653.7 936.3 649.8 942.2 645.7 948 641.5 953.7 637.1 959.4 632.5 964.9 627.8 970.3 622.8 975.6 617.6 980.8 612.2",
        "613 79.8 607 80.5 601 81.3 595 82.2 589 83.2 583 84.4 577 85.7 571 87.1 565 88.6 559 90.1 553 91.8 547 93.5 541 95.3 535 97.2 529 99.1 523 101.1 517 103 511 105 505 107 499 109.1 493 111.2 487 113.3 481 115.5 475 117.7 469 120 463 122.3 457 124.7 451 127.1 445 129.5 439 132 433 134.5 427 137 421 139.6 415 142.2 409 144.8 403 147.5 397 150.2 391 153 385 155.8 379 158.6 373 161.5 367 164.5 361 167.4 355 170.5 349 173.5 343 176.7 337 179.8 331 183 325 186.3 319 189.6 313 193 307 196.4 301 199.9 295 203.4 289 206.9 283 210.5 277 214.1 271 217.8 265 221.6 259 225.4 253 229.3 247 233.2 241 237.2 235 241.3 229 245.4 223 249.6 217 253.9 211 258.2 205 262.6 199 267.1 193 271.6 187 276.3 181 281 175 285.7 169 290.6 163 295.5 157 300.5 151 305.6 144.9 310.9 138.9 316.2 132.8 321.6 126.7 327.1 120.6 332.8 114.3 338.4 108.1 344.2 102 350 96 355.9 90.2 361.9 84.5 367.9 79.1 373.9 74 379.9 69.3 385.9 64.8 392 60.8 398 57.3 404.1 54.2 410.1 51.6 416 49.5 422"
    ]
    static let lines: Path = {
        var p = Path()
        for (i, line) in DogfoodMark.points.enumerated() {
            let v = line.split(separator: " ").compactMap { Double($0) }
            var k = 0
            while k + 1 < v.count {
                let pt = CGPoint(x: v[k], y: v[k + 1])
                if k == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
                k += 2
            }
            if DogfoodMark.closed[i] { p.closeSubpath() }
        }
        return p
    }()
    func path(in rect: CGRect) -> Path {
        let b = Self.ink, s = min(rect.width / b.width, rect.height / b.height)
        let ox = rect.minX + (rect.width - b.width * s) / 2, oy = rect.minY + (rect.height - b.height * s) / 2
        let t = CGAffineTransform(translationX: -b.minX, y: -b.minY)
            .concatenating(CGAffineTransform(scaleX: s, y: s))
            .concatenating(CGAffineTransform(translationX: ox, y: oy))
        let style = StrokeStyle(lineWidth: max(34 * s, 1.4), lineCap: .round, lineJoin: .round)
        return Self.lines.applying(t).strokedPath(style)
    }
}
// end contour-mark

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
        case .systemMedium:
            let rows: [String] = [subline, r.bedtime, r.next, r.lastPerf, r.session].compactMap { $0 }
            ZStack(alignment: .topLeading) {
                ContourCorner(ink: pal.ink)
                HStack(alignment: .top, spacing: 18) {
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                            Text("CHARGE").font(.system(size: 10, weight: .medium)).kerning(1.6).foregroundColor(pal.dim)
                            BatteryGlyph(level: r.charge).foregroundColor(pal.dim).scaleEffect(0.7)
                        }
                        Text(chargeText).font(.system(size: 64, weight: .light)).foregroundColor(pal.ink)
                        Spacer(minLength: 0)
                        if let u = r.updatedAt {
                            Text(u, style: .time).font(.system(size: 10)).foregroundColor(pal.dim)
                        }
                    }
                    VStack(alignment: .leading, spacing: 0) {
                        Spacer(minLength: 0)
                        ForEach(Array(rows.prefix(4).enumerated()), id: \.offset) { item in
                            let i = item.offset, line = item.element
                            Rectangle().fill(pal.ink.opacity(0.25)).frame(height: 0.5)
                            Text(line).font(.system(size: 12, weight: i == 0 ? .regular : .medium))
                                .foregroundColor(i == 0 ? pal.dim : pal.ink).lineLimit(1).minimumScaleFactor(0.8)
                                .frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 5)
                        }
                    }
                    .frame(maxWidth: .infinity)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                DogfoodMark().fill(pal.ink).frame(width: 21, height: 18)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
            }
            .dogfoodBackground(false, paper: pal.paper)
        default:
            ZStack(alignment: .topLeading) {
                ContourCorner(ink: pal.ink)
                VStack(alignment: .leading, spacing: 4) {
                    HStack(alignment: .center, spacing: 6) {
                        Text("CHARGE").font(.system(size: 10, weight: .medium)).kerning(1.6).foregroundColor(pal.dim)
                        BatteryGlyph(level: r.charge).foregroundColor(pal.dim).scaleEffect(0.7)
                        Spacer(minLength: 0)
                        DogfoodMark().fill(pal.ink).frame(width: 21, height: 18)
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

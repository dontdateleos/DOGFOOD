import SwiftUI
import UIKit
import UniformTypeIdentifiers
import AppCore

/* The share card (stShareCard), drawn as the old app's canvas draws it: 1080 x 1350, paper, the
   contour lines of the card's seed (the field sampled 700 deep, scaled from 300 wide); laid out as
   a gig poster: the session's number in the corner, the label opposite, the big words or figure
   light and as large as fit, the lines under them, and UPTEMPO with the day under a dashed line.
   Share hands the PNG to the share sheet. */
enum ShareCardArt {
    static let W: CGFloat = 1080, H: CGFloat = 1350

    /// The kind's colour, white words (black on lime), the corner in another tab's.
    @MainActor static func png(_ c: ShareCard, theme: Theme) -> Data? {
        let tab: Tab = c.kind == "best" ? .train : c.kind == "mobility" ? .recover : c.kind == "run" || c.kind == "cardio" ? .build : .fuel
        let pair = theme.moment(tab)
        let paper = UIColor(pair.ground), ink = UIColor(pair.words)
        let chip = UIColor(tab == .build ? Tab.fuel.band : Tab.build.band)
        let fmt = UIGraphicsImageRendererFormat(); fmt.scale = 1; fmt.opaque = true
        let img = UIGraphicsImageRenderer(size: CGSize(width: W, height: H), format: fmt).image { r in
            let g = r.cgContext
            paper.setFill(); g.fill(CGRect(x: 0, y: 0, width: W, height: H))
            // The lines: every level of the field, in the 300-wide space scaled to the card.
            let k = W / 300
            g.saveGState(); g.scaleBy(x: k, y: k)
            g.setStrokeColor(ink.withAlphaComponent(0.3).cgColor); g.setLineWidth(3 / k)
            for l in Contours.levels(seed: c.seed, amp: c.amp, height: 700) { g.addPath(l.cgPath) }
            g.strokePath(); g.restoreGState()
            // The corner: how many sessions have been logged. The label opposite.
            if c.number > 0 {
                let f = font("Inter-Medium", 64), s = "\(c.number)", w = max(196, width(s, f, kern: 0) + 96)
                chip.setFill(); g.fill(CGRect(x: 0, y: 0, width: w, height: 176))
                text(s, f, UIColor(hex: 0x111111), kern: 0, x: (w - width(s, f, kern: 0)) / 2, baseline: 111)
            }
            let label = c.label.uppercased(), lf = font("Inter-Medium", 38)
            text(label, lf, ink, kern: 4.6, x: W - 64 - width(label, lf, kern: 4.6), baseline: 100)
            // A lift's new best leads with its figure: "Back Squat 107.5 kg × 5" is the name, then the number.
            var head = c.big.components(separatedBy: "\n"), figure: String? = nil
            if c.label == "New best", let at = c.big.range(of: #"\d[\d.,]*"#, options: .regularExpression) {
                head = [String(c.big[..<at.lowerBound]).trimmingCharacters(in: .whitespaces)].filter { !$0.isEmpty }
                figure = String(c.big[at])
                head.append(String(c.big[at.upperBound...]).trimmingCharacters(in: .whitespaces))
            }
            func fit(_ s: [String], _ from: CGFloat, _ least: CGFloat, _ tight: CGFloat) -> CGFloat {
                var size = from
                while size > least, !s.allSatisfy({ width($0, font("Urbanist-Regular", size), kern: -size * tight) <= W - 128 }) { size -= 6 }
                return size
            }
            if let figure {
                let name = head.count > 1 ? [head[0]] : [], tail = head.last ?? ""
                let a = fit(name, 180, 64, 0.033), b = fit([figure], 400, 120, 0.04)
                for t in name { text(t, font("Urbanist-Regular", a), ink, kern: -a * 0.033, x: 60, baseline: 420) }
                text(figure, font("Urbanist-Regular", b), ink, kern: -b * 0.04, x: 46, baseline: 860)
                var ts: CGFloat = 50
                while ts > 28, width(tail, font("Inter-Medium", ts), kern: 0) > W - 128 { ts -= 2 }
                text(tail, font("Inter-Medium", ts), ink, kern: 0, x: 64, baseline: 960)
            } else {
                let a = fit(head, 230, 64, 0.033)
                var y: CGFloat = 480
                for t in head { text(t, font("Urbanist-Regular", a), ink, kern: -a * 0.033, x: 60, baseline: y); y += a * 1.02 }
            }
            var y: CGFloat = figure == nil ? 1130 - CGFloat(min(c.lines.count, 4) - 1) * 62 : 1040
            for t in c.lines.prefix(figure == nil ? 4 : 2) {
                // A long line is drawn smaller rather than off the card, then cut with dots.
                var size: CGFloat = 44, s: String = t
                while size > 30, width(s, font("Inter-Medium", size), kern: 0) > W - 128 { size -= 2 }
                while s.count > 4, width(s, font("Inter-Medium", size), kern: 0) > W - 128 { s = String(s.dropLast(2)).trimmingCharacters(in: .whitespaces) + "\u{2026}" }
                text(s, font("Inter-Medium", size), ink, kern: 0, x: 64, baseline: y); y += 62
            }
            // Under the dashed line: the mark and the name, the day at the right.
            g.saveGState()
            g.setStrokeColor(ink.withAlphaComponent(0.7).cgColor); g.setLineWidth(3); g.setLineDash(phase: 0, lengths: [10, 10])
            g.move(to: CGPoint(x: 0, y: 1190)); g.addLine(to: CGPoint(x: W, y: 1190)); g.strokePath()
            g.restoreGState()
            g.addPath(LogoMark().path(in: CGRect(x: 64, y: 1236, width: 68, height: 68)).cgPath); g.setFillColor(ink.cgColor); g.fillPath()
            text("UPTEMPO", font("Inter-Medium", 36), ink, kern: 5, x: 154, baseline: 1284)
            // The week's card says its week at the top already.
            if c.seed != 3 {
                let df = font("Inter-Medium", 38)
                text(c.date, df, ink, kern: 0, x: W - 64 - width(c.date, df, kern: 0), baseline: 1284)
            }
        }
        return img.pngData()
    }

    static func font(_ name: String, _ size: CGFloat) -> UIFont { UIFont(name: name, size: size) ?? .systemFont(ofSize: size) }
    static func width(_ s: String, _ f: UIFont, kern: CGFloat) -> CGFloat {
        NSAttributedString(string: s, attributes: [.font: f, .kern: kern]).size().width
    }
    /// Draws one line with its baseline at `baseline`, as fillText does.
    static func text(_ s: String, _ f: UIFont, _ c: UIColor, kern: CGFloat, x: CGFloat, baseline: CGFloat) {
        NSAttributedString(string: s, attributes: [.font: f, .foregroundColor: c, .kern: kern]).draw(at: CGPoint(x: x, y: baseline - f.ascender))
    }
}

private extension UIColor {
    convenience init(hex: UInt32) {
        self.init(red: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255, blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
    }
}

/// What ShareLink hands over: the card, drawn when the share sheet asks for it.
struct ShareCardItem: Transferable {
    let card: ShareCard
    let theme: Theme
    let day: AppDay
    let records: RecordBag
    @MainActor init(card: ShareCard, app: AppModel) {
        self.card = card; theme = app.theme; day = app.day; records = app.records
    }
    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .png) { item in
            guard let d = await ShareCardArt.png(item.card.stamped(day: item.day, records: item.records), theme: item.theme) else { throw CocoaError(.fileWriteUnknown) }
            return d
        }
        .suggestedFileName("uptempo.png")
    }
}

/// -PMScreen sharecard / sharebest: the card itself, full width at the top, to compare with
/// the old app's canvas.
struct ShareCardPreview: View {
    @Environment(AppModel.self) private var app
    let card: ShareCard
    var body: some View {
        VStack(spacing: 0) {
            if let d = ShareCardArt.png(card.stamped(day: app.day, records: app.records), theme: app.theme), let ui = UIImage(data: d) {
                Image(uiImage: ui).resizable().aspectRatio(contentMode: .fit).frame(maxWidth: 390)
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity).background(Color.black).ignoresSafeArea()
    }
}

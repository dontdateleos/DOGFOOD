import SwiftUI
import UIKit
import UniformTypeIdentifiers
import AppCore

/* The share card (stShareCard), drawn as the old app's canvas draws it: 1080 x 1350, paper, the
   contour lines of the card's seed at 40% (the field sampled 700 deep, scaled from 300 wide), the
   label in spaced capitals, the big words light and as large as fit, up to four lines under them,
   and the mark with UPTEMPO at the bottom left. Share hands the PNG to the share sheet. */
enum ShareCardArt {
    static let W: CGFloat = 1080, H: CGFloat = 1350

    @MainActor static func png(_ c: ShareCard, black: Bool) -> Data? {
        let paper = UIColor(hex: black ? 0x0C0C0C : 0xE9E7E2), ink = UIColor(hex: black ? 0xEFECE4 : 0x111111)
        let dim = UIColor(hex: black ? 0xA8A49A : 0x6B6860)
        let fmt = UIGraphicsImageRendererFormat(); fmt.scale = 1; fmt.opaque = true
        let img = UIGraphicsImageRenderer(size: CGSize(width: W, height: H), format: fmt).image { r in
            let g = r.cgContext
            paper.setFill(); g.fill(CGRect(x: 0, y: 0, width: W, height: H))
            // The lines: every level of the field, in the 300-wide space scaled to the card.
            let k = W / 300
            g.saveGState(); g.scaleBy(x: k, y: k)
            g.setStrokeColor(ink.withAlphaComponent(0.4).cgColor); g.setLineWidth(3 / k)
            for l in Contours.levels(seed: c.seed, amp: c.amp, height: 700) { g.addPath(l.cgPath) }
            g.strokePath(); g.restoreGState()
            text(c.label.uppercased(), font("Inter-Medium", 30), ink, kern: 4, x: 80, baseline: 130)
            // The big words: from 190 down by 6 until every line fits 920 wide (measured, as the
            // canvas does, with the label's 4 px spacing still set).
            let big = c.big.components(separatedBy: "\n")
            var size: CGFloat = 190
            while size > 64 {
                let f = font("Inter-Light", size)
                if big.allSatisfy({ width($0, f, kern: 4) <= W - 160 }) { break }
                size -= 6
            }
            var y: CGFloat = 620
            for t in big { text(t, font("Inter-Light", size), ink, kern: -size * 0.04, x: 80, baseline: y); y += size * 1.02 }
            y += 40
            for t in c.lines.prefix(4) { text(t, font("Inter-Regular", 44), ink.withAlphaComponent(0.85), kern: 0, x: 80, baseline: y); y += 64 }
            // The mark and the name, bottom left.
            // The contour mark 96 tall (lines 4 px), its foot where the old mark's was.
            let mark = LogoMark().path(in: CGRect(x: 80, y: H - 233, width: 96 * 965.3 / 812.4, height: 96))
            g.addPath(mark.cgPath); g.setFillColor(ink.cgColor); g.fillPath()
            text("UPTEMPO", font("Inter-Medium", 30), dim, kern: 4, x: 80, baseline: H - 80)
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
    let black: Bool
    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .png) { item in
            guard let d = await ShareCardArt.png(item.card, black: item.black) else { throw CocoaError(.fileWriteUnknown) }
            return d
        }
        .suggestedFileName("uptempo.png")
    }
}

/// -PMScreen sharecard / sharecardbest: the card itself, full width at the top, to compare with
/// the old app's canvas.
struct ShareCardPreview: View {
    @Environment(AppModel.self) private var app
    let card: ShareCard
    var body: some View {
        VStack(spacing: 0) {
            if let d = ShareCardArt.png(card, black: app.theme.mode == .black), let ui = UIImage(data: d) {
                Image(uiImage: ui).resizable().aspectRatio(contentMode: .fit).frame(maxWidth: 390)
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity).background(Color.black).ignoresSafeArea()
    }
}

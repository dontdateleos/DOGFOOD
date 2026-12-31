import SwiftUI
import AppCore

/* FIGURE CONTACT SHEETS (debug builds; launch argument -PMScreen figures, with -PMTheme).
   The bodies alternate, a man's then a woman's. Every figure, in the order spec/figures.json lists them, at the end of its move, large and in
   full, 9 across and 9 down a page (120 x 120, the id under it): the same pages
   tools/figures-web.mjs shoots from the current app. Each page is drawn at 1x with ImageRenderer
   into Documents/figures/native-<page>-<theme>.png (the screens job copies them out of the
   simulator); the screen shows the first page. Page 0 is the closer look tools/figures-web.mjs
   also draws: nine figures of different rigs halfway through the move, 360 x 360 each. */
#if DEBUG
enum FigureSheet {
    static var requested: Bool { UserDefaults.standard.string(forKey: "PMScreen") == "figures" }
    /// -PMScreen loghero: the log sheet on Lifts, scrolled to the lift being logged (its figure).
    static var heroShot: Bool { UserDefaults.standard.string(forKey: "PMScreen") == "loghero" }
    /// Shots whose figures stand at the end of their move (k = 1), as the web shots repaint them.
    static var figuresHeld: Bool { ["loghero", "howto", "howtosetup", "howtofault", "howtofront"].contains(UserDefaults.standard.string(forKey: "PMScreen") ?? "") }
    static let cols = 9, rows = 9, cell: CGFloat = 120, label: CGFloat = 16
    static let detail = ["back_squat", "deadlift", "kettlebell_swing", "lateral_raise", "pull_up", "sprint_acceleration", "landmine_rotation", "d_cat_cow", "d_jrope"]
}

struct FigurePage: View {
    let ids: [String]
    let theme: Theme
    var detail = false
    var body: some View {
        let cols = detail ? 3 : FigureSheet.cols, rows = detail ? 3 : FigureSheet.rows, cell: CGFloat = detail ? 360 : FigureSheet.cell
        VStack(alignment: .leading, spacing: 0) {
            ForEach(0..<rows, id: \.self) { r in
                HStack(spacing: 0) {
                    ForEach(0..<cols, id: \.self) { c in
                        let i = r * cols + c
                        VStack(spacing: 0) {
                            if i < ids.count {
                                BodyStill(frame: BodyShot(id: ids[i], view: .side, form: .right, woman: i % 2 == 1, black: theme.mode == .black, px: detail ? 360 : 128, small: !detail).draw(detail ? BodyShot.steps / 2 : BodyShot.steps), theme: theme)
                                    .frame(width: cell, height: cell)
                                // Centred when it fits; cut on the right when it does not, as the web's line is.
                                Text(ids[i]).font(Inter.font(10, 500)).foregroundStyle(theme.ink.opacity(0.62))
                                    .lineLimit(1).fixedSize()
                                    .frame(minWidth: cell, alignment: .center)
                                    .frame(width: cell, height: FigureSheet.label, alignment: .topLeading).clipped()
                            }
                        }
                        .frame(width: cell, height: cell + FigureSheet.label, alignment: .top)
                    }
                }
            }
        }
        .frame(width: CGFloat(FigureSheet.cols) * FigureSheet.cell, height: CGFloat(FigureSheet.rows) * (FigureSheet.cell + FigureSheet.label), alignment: .topLeading)
        .background(theme.paper)
    }
}

struct FigureSheetScreen: View {
    let theme = Theme(mode: Launch.read().theme ?? .white)
    @State private var status = "drawing"
    var body: some View {
        let ids = Figures.bundled?.ids ?? []
        let per = FigureSheet.cols * FigureSheet.rows
        ZStack(alignment: .topLeading) {
            theme.paper.ignoresSafeArea()
            ScrollView([.horizontal, .vertical]) { FigurePage(ids: Array(ids.prefix(per)), theme: theme) }
            Text(status).font(Inter.font(11, 500)).foregroundStyle(theme.ink).padding(8).background(theme.paper).padding(.top, 50)
        }
        .task { @MainActor in
            let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("figures")
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            let pages = (ids.count + per - 1) / per
            for p in 0...pages {
                let page = p == 0 ? FigurePage(ids: FigureSheet.detail, theme: theme, detail: true)
                                  : FigurePage(ids: Array(ids[((p - 1) * per)..<min(ids.count, p * per)]), theme: theme)
                let r = ImageRenderer(content: page)
                r.scale = 1
                if let png = r.uiImage?.pngData() { try? png.write(to: dir.appendingPathComponent("native-\(p)-\(theme.mode.rawValue).png")) }
            }
            status = "\(ids.count) figures, \(pages) pages written"
            print("FIGURE SHEETS WRITTEN \(pages)")
        }
    }
}
#endif

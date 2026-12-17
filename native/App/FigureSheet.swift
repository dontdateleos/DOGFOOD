import SwiftUI
import AppCore

/* FIGURE CONTACT SHEETS (debug builds; launch argument -PMScreen figures, with -PMTheme).
   Every figure, in the order spec/figures.json lists them, at the end of its move, large and in
   full, 9 across and 9 down a page (120 x 120, the id under it): the same pages
   tools/figures-web.mjs shoots from the current app. Each page is drawn at 1x with ImageRenderer
   into Documents/figures/native-<page>-<theme>.png (the screens job copies them out of the
   simulator); the screen shows the first page. */
#if DEBUG
enum FigureSheet {
    static var requested: Bool { UserDefaults.standard.string(forKey: "PMScreen") == "figures" }
    static let cols = 9, rows = 9, cell: CGFloat = 120, label: CGFloat = 16
}

struct FigurePage: View {
    let ids: [String]
    let theme: Theme
    var body: some View {
        let t = Figures.bundled
        VStack(alignment: .leading, spacing: 0) {
            ForEach(0..<FigureSheet.rows, id: \.self) { r in
                HStack(spacing: 0) {
                    ForEach(0..<FigureSheet.cols, id: \.self) { c in
                        let i = r * FigureSheet.cols + c
                        VStack(spacing: 0) {
                            if i < ids.count {
                                FigureCanvas(node: t?.svg(ids[i], 1, uid: "c\(i)"), theme: theme)
                                    .frame(width: FigureSheet.cell, height: FigureSheet.cell)
                                Text(ids[i]).font(Inter.font(10, 500)).foregroundStyle(theme.ink.opacity(0.62))
                                    .lineLimit(1).fixedSize()
                                    .frame(width: FigureSheet.cell, height: FigureSheet.label, alignment: .top).clipped()
                            }
                        }
                        .frame(width: FigureSheet.cell, height: FigureSheet.cell + FigureSheet.label, alignment: .top)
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
            for p in 0..<pages {
                let r = ImageRenderer(content: FigurePage(ids: Array(ids[(p * per)..<min(ids.count, (p + 1) * per)]), theme: theme))
                r.scale = 1
                if let png = r.uiImage?.pngData() { try? png.write(to: dir.appendingPathComponent("native-\(p + 1)-\(theme.mode.rawValue).png")) }
            }
            status = "\(ids.count) figures, \(pages) pages written"
            print("FIGURE SHEETS WRITTEN \(pages)")
        }
    }
}
#endif

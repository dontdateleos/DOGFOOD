import SwiftUI
import AppCore

/* HOW TO (lfOpenTips, lfSheet): a lift's name on Train, or How-to in a lift's menu in the log
   sheet, opens this from the bottom: the title and Close in small capitals on the tab's colour,
   the lift's figure as a 240 pt hero moving through its rep, three cues, the common mistake and
   the library's note. It comes up on the sheets' spring; the scrim behind it closes it too. */
struct HowToSheet: View {
    @Environment(AppModel.self) private var app
    let name: String
    let close: () -> Void

    var body: some View {
        let theme = app.theme
        let t = HowTo(name: name, content: app.content)
        let fig = Figures.bundled?.figure(for: name)
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(t.title.uppercased()).studio(11, 500, tracking: 0.99).sheetTitleRise()
                Spacer()
                Button(action: close) { Text("CLOSE").studio(11, 500, tracking: 0.99).contentShape(Rectangle()) }
                    .buttonStyle(.studio)
            }
            .foregroundStyle(theme.ink)
            .padding(.bottom, 8)
                VStack(alignment: .leading, spacing: 0) {
                    if let fig {
                        FigureView(id: fig, theme: theme)
                            .frame(maxWidth: .infinity).frame(height: 240)
                            .background(RoundedRectangle(cornerRadius: 18).fill(figureWell.opacity(0.07)))
                            .clipShape(RoundedRectangle(cornerRadius: 18))
                            .padding(.top, 2).padding(.bottom, 10)
                    }
                    VStack(alignment: .leading, spacing: 10) {
                        ForEach(t.cues, id: \.self) { c in
                            HStack(alignment: .firstTextBaseline, spacing: 10) {
                                Text("\u{2022}").studio(15, 400)
                                Text(c).studio(15, 400).lineSpacing(7.5).fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }
                    .foregroundStyle(theme.ink)
                    .padding(.vertical, 8)
                    Text("Common mistake: \(t.bad)").studio(14, 400).foregroundStyle(theme.ink).padding(.vertical, 6)
                        .fixedSize(horizontal: false, vertical: true)
                    if let w = t.why {
                        Text(w).studio(12, 400).foregroundStyle(theme.ink).padding(.top, 12).fixedSize(horizontal: false, vertical: true)
                    }
                }
        }
        .padding(.top, 16).padding(.horizontal, gutter).padding(.bottom, 22)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(alignment: .top) {
            // The tab's colour at the top: solid for 32 pt, gone by 64.
            VStack(spacing: 0) {
                theme.band(.train).frame(height: 32)
                LinearGradient(colors: [theme.band(.train), theme.band(.train).opacity(0)], startPoint: .top, endPoint: .bottom).frame(height: 32)
                Spacer(minLength: 0)
            }
        }
        .background(theme.paper.ignoresSafeArea(edges: .bottom))
        .overlay(alignment: .top) { Rectangle().fill(theme.ink).frame(height: 1) }
    }
}

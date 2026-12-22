import SwiftUI
import AppCore
import StoreCore

/* HOW TO (lfOpenTips, lfSheet): a lift's name on Train, or How-to in a lift's menu in the log
   sheet, opens this from the bottom: the title and Close in small capitals on the tab's colour,
   the lift's figure as a 240 pt hero moving through its rep, three cues, the common mistake and
   the library's note. It comes up on the sheets' spring; the scrim behind it closes it too. */
struct HowToSheet: View {
    @Environment(AppModel.self) private var app
    let name: String
    /// Opened from Train's session rows: today's planned lift gets Swap (LiftSwap writes the plan).
    var swappable = false
    let close: () -> Void
    @State private var choosing = false

    var body: some View {
        if choosing, let it = swapItem { swapList(it) } else { guide }
    }

    /// Today's planned lift by this name, when the sheet may swap it.
    private var swapItem: LiftSwap.Item? {
        guard swappable else { return nil }
        let today: String = app.day.today
        return LiftSwap.upcoming(day: app.day, records: app.records).first { $0.date == today && $0.name == name }
    }

    private func swapList(_ it: LiftSwap.Item) -> some View {
        let idx = app.model("liftIndex") { LiftSwap.index(records: $0.records, content: $0.content) }
        let rows: [LiftSwap.Row] = LiftSwap.choices(idx, for: it, query: "", content: app.content)
        let items: [PickListSheet.Item] = rows.map { PickListSheet.Item(id: $0.key, title: $0.name, sub: $0.sub) }
        return PickListSheet(title: "Swap " + it.name, lead: nil, items: items, search: true,
                             pick: { p in doSwap(it, to: p.title) }, close: { choosing = false })
    }

    /// The pick writes today's plan; the toast has Undo (what each key held before).
    private func doSwap(_ it: LiftSwap.Item, to newName: String) {
        guard let s = LiftSwap.swap(it, to: newName, records: app.records, content: app.content) else { close(); return }
        let before: [RecordWrite] = s.writes.map { w in (key: w.key, value: app.records[w.key]) }
        app.write(PlanKeep.marking(s.writes))
        close()
        app.showToast(s.say, undo: { [app] in app.write(before) })
    }

    @ViewBuilder private var guide: some View {
        let theme = app.theme
        let t = HowTo(name: name, content: app.content)
        let fig = Figures.bundled?.figure(for: name)
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(t.title.uppercased()).studio(11, 500, tracking: 0.99).sheetTitleRise()
                Spacer()
                RoundIconButton(kind: .close, theme: theme.on(.train), action: close)
            }
            .foregroundStyle(theme.on(.train).ink)
            .bandTop(theme.band(.train), paper: theme.paper, inset: 16, foot: 4, fade: 50, bleed: gutter)
            .padding(.bottom, 26)
            if swapItem != nil {
                OutlinePill(title: "Swap", theme: theme) { withAnimation { choosing = true } }
                    .accessibilityHint("Pick another lift for today")
                    .padding(.bottom, 10)
            }
            // At large text on a small phone the words scroll; the title and Close stay.
            ViewThatFits(in: .vertical) {
                words(t, fig, theme)
                ScrollView { words(t, fig, theme) }.scrollIndicators(.hidden)
            }
        }
        .padding(.top, 16).padding(.horizontal, gutter).padding(.bottom, 22)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(theme.paper.ignoresSafeArea(edges: .bottom))
        .overlay(alignment: .top) { Rectangle().fill(theme.ink).frame(height: 1) }
    }

    private func words(_ t: HowTo, _ fig: String?, _ theme: Theme) -> some View {
                VStack(alignment: .leading, spacing: 0) {
                    if let fig {
                        // Inset in its well: the feet and the floor line clear the card's bottom edge.
                        FigureView(id: fig, theme: theme)
                            .padding(.top, 10).padding(.bottom, 26).padding(.horizontal, 16)
                            .frame(maxWidth: .infinity).frame(height: 240)
                            .background(RoundedRectangle(cornerRadius: 18).fill(figureWell.opacity(0.07)))
                            .clipShape(RoundedRectangle(cornerRadius: 18))
                            .padding(.top, 2).padding(.bottom, 10)
                    }
                    VStack(alignment: .leading, spacing: 10) {
                        ForEach(t.cueTexts, id: \.self) { c in
                            HStack(alignment: .firstTextBaseline, spacing: 10) {
                                Text("\u{2022}").studio(15, 400)
                                Text(app.units.text(c)).studio(15, 400).lineSpacing(7.5).fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }
                    .foregroundStyle(theme.ink)
                    .padding(.vertical, 8)
                    Text("Common mistake: " + afterColon(t.bad)).studio(14, 400).foregroundStyle(theme.ink).padding(.vertical, 6)
                        .fixedSize(horizontal: false, vertical: true)
                    if let w = t.why {
                        Text(w).studio(12, 400).foregroundStyle(theme.ink).padding(.top, 12).fixedSize(horizontal: false, vertical: true)
                    }
                }
    }
}

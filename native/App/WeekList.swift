import SwiftUI
import AppCore

/* Train › Week: the seven days between hairlines, today's larger. A session opens what it is (the
   logged one's page, today's to log, another day's options); the day's name always opens the day's
   options; a day held and dragged onto another trades with it. */
struct WeekList: View {
    @Environment(AppModel.self) private var app
    let week: TrainWeek
    let theme: Theme
    @State private var over: String? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(week.days, id: \.date) { d in
                Rule(theme: theme)
                day(d)
            }
            Rule(theme: theme)
            Text("Tap a day\u{2019}s name to change it. Hold and drag to swap two.").studio(13, 500)
                .foregroundStyle(theme.dim).fixedSize(horizontal: false, vertical: true).padding(.top, 14)
        }
        .padding(.horizontal, gutter)
    }

    private func day(_ d: TrainWeek.Day) -> some View {
        let on = week.cards.filter { $0.date == d.date }
        return HStack(alignment: .top, spacing: 0) {
            Button { app.trainSheet = .dayOptions(d.date) } label: {
                Text(d.name.capitalized).studio(14, 500).opacity(on.isEmpty && !d.today ? 0.62 : 1)
                    .frame(width: 54, alignment: .leading).frame(minHeight: d.today ? 60 : 44).contentShape(Rectangle())
            }
            .buttonStyle(.studio)
            .accessibilityLabel(TrainView.spokenDay(d, on, off: isOff(d))).accessibilityHint("Change this day")
            .accessibilityIdentifier("week-\(d.name.lowercased())")
            VStack(alignment: .leading, spacing: 0) {
                if on.isEmpty {
                    Button { app.trainSheet = .dayOptions(d.date) } label: { rest(d) }
                        .buttonStyle(.studio).accessibilityHidden(true)
                }
                ForEach(on.indices, id: \.self) { i in
                    Button { open(on[i]) } label: { session(on[i], today: d.today, score: on[i].state == .done && i == on.lastIndex(where: { $0.state == .done }) ? d.score : nil) }
                        .buttonStyle(.studio)
                        .accessibilityLabel(voice(d.name.capitalized, on[i].title, on[i].left, on[i].right, Self.spoken(on[i].state)))
                }
            }
        }
        .foregroundStyle(theme.ink)
        .background(theme.ink.opacity(over == d.date ? 0.08 : 0))
        .contentShape(Rectangle())
        // Hold a day and drag it onto another: the two trade (moveDayPlan).
        .draggable(d.date) { Text(d.name.capitalized).studio(12, 500).padding(10).background(Capsule().fill(theme.paper)) }
        .dropDestination(for: String.self) { items, _ in trade(items.first, with: d.date) }
            isTargeted: { on in if on { over = d.date } else if over == d.date { over = nil } }
    }

    private func isOff(_ d: TrainWeek.Day) -> Bool { app.records["dayoff:\(d.date)"] != nil }

    private func rest(_ d: TrainWeek.Day) -> some View {
        Text(isOff(d) ? "Day off" : week.cards.isEmpty ? "Nothing planned" : "Rest").studio(d.today ? 26 : 15, d.today ? 300 : 500, tracking: d.today ? -0.8 : 0)
            .opacity(d.today ? 1 : 0.62)
            .frame(maxWidth: .infinity, minHeight: d.today ? 60 : 44, alignment: .leading).contentShape(Rectangle())
    }

    /// Its name, then a tick (and the day's score), how long, or that it was missed.
    private func session(_ c: TrainWeek.Session, today: Bool, score: Int?) -> some View {
        HStack(spacing: 10) {
            Text(c.title).studio(today ? 26 : 15, today ? 300 : 500, tracking: today ? -0.8 : 0).lineLimit(1).minimumScaleFactor(0.7)
            Spacer(minLength: 4)
            if c.state == .done {
                if let score { Text("\(score)").studio(15, 500) }
                TickMark().stroke(theme.ink, style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round)).frame(width: 14, height: 14)
            } else {
                Text(c.state == .missed ? "Missed" : c.left.isEmpty ? c.right : c.left).studio(15, 500).fixedSize()
                    .opacity(c.state == .missed ? 0.62 : 1)
            }
        }
        .frame(minHeight: today ? 60 : 44).contentShape(Rectangle())
    }

    private static func spoken(_ s: TrainWeek.Session.State) -> String {
        switch s {
        case .done: return "done, opens it"
        case .now: return "today, starts it"
        case .ahead: return "planned, change the day"
        case .missed: return "missed, change the day"
        }
    }

    private func open(_ c: TrainWeek.Session) {
        Haptics.play(.tap)
        switch c.state {
        // An old record with no time has no page: its day's options.
        case .done: if let t = c.timestamp { app.pushTrack("workout:\(c.date):\(t)") } else { app.trainSheet = .dayOptions(c.date) }
        case .now: if let s = c.slot { app.openLog(date: c.date, slot: s) }
        case .ahead, .missed: app.trainSheet = .dayOptions(c.date)
        }
    }

    private func trade(_ from: String?, with to: String) -> Bool {
        guard let from, from != to else { return false }
        let out = TrainMore.moveDay(from, to: to, day: app.day, records: app.records, content: app.content)
        if out.isError { if !out.message.isEmpty { app.showToast(out.message) }; return false }
        app.write(out.writes)
        let undo = out.undo
        Haptics.play(.thud)
        app.showToast(out.message, undo: { app.write(LogSheet.restoreWeek(undo, records: app.records)) })
        return true
    }
}

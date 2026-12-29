import SwiftUI
import AppCore

/* The week page, on Progress: the week said once (AppCore WeekFacts), the minutes a day on one card, then last
   week, the review, the block and everything kept, a row each. */
struct WeekPage: View {
    @Environment(AppModel.self) private var app
    @State private var twelve = false

    var body: some View {
        let theme = app.theme, w = app.trainWeekModel
        let f = WeekFacts(w, day: app.day, records: app.records, content: app.content)
        let h = app.trackHistoryModel()
        VStack(alignment: .leading, spacing: 0) {
            PageHeader(title: "This week", sub: w.streak)
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .lastTextBaseline, spacing: 8) {
                    Text("\(f.done)").studio(80, 400, tracking: -5).fixedSize()
                    Text(f.of > f.done ? "of \(f.of) sessions" : f.done == 1 ? "session" : "sessions").studio(22, 400, tracking: -0.22)
                }
                .frame(height: 78).padding(.leading, -4)
                .accessibilityElement(children: .ignore).accessibilityLabel(f.of > f.done ? "\(f.done) of \(f.of) sessions" : "\(f.done) session\(f.done == 1 ? "" : "s")")
                .accessibilityIdentifier("week-count")
                Text(f.line).studio(15, 500).opacity(0.88).fixedSize(horizontal: false, vertical: true).padding(.top, 12)
            }
            .foregroundStyle(theme.ink).padding(.horizontal, gutter)
            minutes(f, theme).padding(.horizontal, gutter).padding(.top, 22)
            VStack(spacing: 0) {
                if let l = f.last { fact("Last week", l, theme) }
                row("Week in review", nil, theme) { app.reviewOpen = true }
                row("This block", w.focusTitle, theme) { app.trackPage = nil; app.tab = .build; app.buildPage = .block }
                if h.hasAny {
                    row("Last 12 weeks", "\(h.workouts) session\(h.workouts == 1 ? "" : "s") \u{00B7} \(h.totalTime)", theme, opens: true) { withAnimation(Motion.collapse.animation) { twelve.toggle() } }
                    if twelve { weeks(h, theme).padding(.vertical, 14) }
                    row("All sessions", nil, theme) { app.pushTrack("all") }
                    if !h.prs.isEmpty { row("New bests", "\(h.prs.count) in 12 weeks", theme) { app.pushTrack("prs") } }
                    row("Lifts", nil, theme) { app.pushTrack("lifts") }
                    row("Blocks", nil, theme) { app.pushTrack("blocks") }
                }
            }
            .padding(.horizontal, gutter).padding(.top, 14).id("train-history")
        }
        .onAppear { if MotionShots.screen == "history" { twelve = true } }
    }

    /// The minutes each day: solid where done, an outline where still planned.
    private func minutes(_ f: WeekFacts, _ theme: Theme) -> some View {
        let hi = max(1, f.bars.map { $0.done + $0.planned }.max() ?? 1), H: CGFloat = 96
        return VStack(alignment: .leading, spacing: 0) {
            Text("MINUTES A DAY").studio(11, 500, tracking: 0.99)
            HStack(alignment: .bottom, spacing: 8) {
                ForEach(f.bars.indices, id: \.self) { i in
                    let b = f.bars[i]
                    VStack(spacing: 8) {
                        VStack(spacing: 3) {
                            if b.planned > 0 {
                                RoundedRectangle(cornerRadius: 5, style: .continuous).strokeBorder(theme.lit.words.opacity(0.7), lineWidth: 1).frame(height: max(8, CGFloat(b.planned / hi) * H))
                            }
                            if b.done > 0 { ChartBar(theme: theme, now: true, corner: 5).frame(height: max(4, CGFloat(b.done / hi) * H)) }
                            if b.done == 0 && b.planned == 0 { RoundedRectangle(cornerRadius: 1).fill(theme.lit.words.opacity(0.3)).frame(height: 2) }
                        }
                        Text(b.letter).studio(11, 500).opacity(b.today ? 1 : 0.6)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .frame(height: H + 26, alignment: .bottom).padding(.top, 16)
        }
        .foregroundStyle(theme.lit.words)
        .padding(.horizontal, 18).padding(.top, 18).padding(.bottom, 14)
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(theme.lit.ground).aboveLines(corner: 22))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Minutes a day. " + f.bars.map { b in
            b.name + ", " + (b.done > 0 ? "\(Int(b.done)) done" + (b.planned > 0 ? " and \(Int(b.planned)) planned" : "") : b.planned > 0 ? "\(Int(b.planned)) planned" : "none")
        }.joined(separator: ". "))
    }

    private func weeks(_ h: TrackHistory, _ theme: Theme) -> some View {
        ChartCard(theme: theme, title: "Sessions a week", from: "12 weeks ago", to: "Now",
                  spoken: "Sessions each week, last 12 weeks: " + h.counts.map(String.init).joined(separator: ", ")) {
            HStack(alignment: .bottom, spacing: 4.5) {
                ForEach(Array(h.bars.enumerated()), id: \.offset) { _, b in
                    ChartBar(theme: theme, now: b.current, corner: 5, tab: .train).opacity(b.empty ? 0.3 : 1).frame(height: b.empty ? 3 : 70 * b.height / 100)
                }
            }
            .frame(height: 70, alignment: .bottom)
        }
    }

    private func fact(_ t: String, _ v: String, _ theme: Theme) -> some View {
        VStack(spacing: 0) {
            HStack { Text(t).studio(15, 500); Spacer(minLength: 8); Text(v).studio(14, 400).foregroundStyle(theme.dim) }.foregroundStyle(theme.ink).lineBox(52)
            Rule(theme: theme)
        }
        .accessibilityElement(children: .ignore).accessibilityLabel(t + ", " + v)
    }
    private func row(_ t: String, _ v: String?, _ theme: Theme, opens: Bool = false, _ tap: @escaping () -> Void) -> some View {
        Button { Haptics.play(.tap); tap() } label: {
            VStack(spacing: 0) {
                HStack(spacing: 10) {
                    Text(t).studio(15, 500)
                    Spacer(minLength: 8)
                    if let v { Text(v).studio(14, 400).foregroundStyle(theme.dim).lineLimit(1).minimumScaleFactor(0.8) }
                    RowChevron(theme: theme).rotationEffect(.degrees(opens && twelve ? 90 : 0))
                }
                .foregroundStyle(theme.ink).lineBox(52)
                Rule(theme: theme)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.studio)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(t + (v.map { ", " + $0 } ?? ""))
        .accessibilityValue(opens ? (twelve ? "Open" : "Closed") : "")
        .accessibilityAddTraits(.isButton)
    }
}

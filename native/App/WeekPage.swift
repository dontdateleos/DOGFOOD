import SwiftUI
import AppCore

/* Behind Train's Week in review and history: this week's sessions, the review, the block, its sets and
   the last 14 days, then the twelve weeks and every session, best, lift and block. */
struct WeekPage: View {
    @Environment(AppModel.self) private var app

    var body: some View {
        let theme = app.theme, w = app.trainWeekModel
        VStack(alignment: .leading, spacing: 0) {
            PageHeader(title: "This week", sub: w.streak)
            PillButton(title: "Week in review", theme: theme) { app.reviewOpen = true }.padding(.horizontal, gutter)
            VStack(spacing: 0) {
                Rule(theme: theme)
                Text(w.statsLine).studio(20, 500, tracking: -0.4).lineLimit(1).minimumScaleFactor(0.8)
                    .foregroundStyle(theme.ink).frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
                Rule(theme: theme)
                Rule(theme: theme).padding(.top, 36)
                Button { app.trackPage = nil; app.tab = .build; app.buildPage = .block } label: {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("Weekly focus").studio(28, 400, tracking: -1.1)
                            Spacer()
                            RowChevron(theme: theme)
                        }
                        HStack(spacing: 12) {
                            VStack(alignment: .leading, spacing: 6) {
                                Text(w.focusTitle).studio(14, 500)
                                HStack(spacing: 4) {
                                    ForEach(0..<max(w.sessionsPlanned, 1), id: \.self) { q in
                                        Capsule().fill(theme.ink.opacity(q < w.workouts ? 1 : 0.2)).frame(height: 4)
                                    }
                                }
                            }
                            Text("\(w.workouts)/\(w.sessionsPlanned)").studio(14, 500)
                        }
                    }
                    .foregroundStyle(theme.ink).padding(.vertical, 14).contentShape(Rectangle())
                }
                .buttonStyle(.studio)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Weekly focus, \(w.focusTitle), \(w.workouts) of \(w.sessionsPlanned) done")
                .accessibilityAddTraits(.isButton)
            }
            .padding(.horizontal, gutter).padding(.top, 24)
            weekFigures(w, theme).padding(.top, 30)
            TrainHistory(h: app.trackHistoryModel()).padding(.top, 44).id("train-history")
        }
    }

    /// The week's sets, the line under them, the streak and the last 14 days as bars.
    private func weekFigures(_ w: TrainWeek, _ theme: Theme) -> some View {
            VStack(alignment: .leading, spacing: 0) {
                Text("TRAINING \u{00B7} THIS WEEK").studio(11, 500, tracking: 1.32)
                if w.isEmpty {
                    Text(EmptyText.trainWeek.title).studio(40, 300, tracking: -1.2).padding(.top, 10)
                    Text(EmptyText.trainWeek.line).studio(14, 500).opacity(0.88).padding(.top, 12)
                } else {
                    HStack(alignment: .lastTextBaseline, spacing: 8) {
                        Text("\(w.sets)").studio(80, 400, tracking: -5).fixedSize()
                        Text("sets").studio(22, 400, tracking: -0.22)
                    }
                    .frame(height: 78).padding(.leading, -4).padding(.top, 7)
                    .accessibilityElement(children: .ignore).accessibilityLabel("\(w.sets) sets this week")
                    Text(w.insight).studio(14, 500).opacity(0.88).padding(.top, 13)
                    Text("SETS \u{00B7} LAST 14 DAYS").studio(11, 500, tracking: 1.32).opacity(0.7).padding(.top, 29)
                    let hi = max(1, w.bars.max() ?? 1), H: CGFloat = 113
                    HStack(alignment: .bottom, spacing: 3.2) {
                        ForEach(w.bars.indices, id: \.self) { i in
                            Rectangle().fill(theme.bar(.train, now: i == w.bars.count - 1))
                                .frame(height: max(3, CGFloat(w.bars[i]) / CGFloat(hi) * H))
                                .frame(maxWidth: .infinity)
                        }
                    }
                    .frame(height: H, alignment: .bottom).padding(.top, 11)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("Sets, last 14 days: " + w.bars.map(String.init).joined(separator: ", ") + ". Today is the last.")
                }
            }
            .foregroundStyle(theme.ink)
            .padding(.horizontal, gutter).padding(.top, 25)
    }
}

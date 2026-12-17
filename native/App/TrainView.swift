import SwiftUI
import AppCore

/* Train: the old app's Workouts tab, Today view. The session card on the band (what today is,
   whether it is under way, the one button), the session-type pills, and the planned lifts
   with the weight the progression aims for. Layout and copy from the current app's Studio
   look (stSessHero, previewWorkout), measured off its screenshots at 390 pt wide. */
struct TrainView: View {
    @Environment(AppModel.self) private var app
    let topInset: CGFloat

    private var firstRun: Bool { !Onboarding.isSetUp(app.records) }

    var body: some View {
        let theme = app.theme
        let s = TrainScreen(app.today)
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                TabHeader(theme: theme, tab: .train, dateLine: s.dateLine, onBand: firstRun && theme.mode == .black)
                segment(theme).padding(.top, 13).rise(0)
                if !Onboarding.isSetUp(app.records) {
                    OnboardingPanel()
                } else if app.trainWeek {
                    weekView(TrainWeek(day: app.day, records: app.records, content: app.content), theme)
                } else {
                hero(s, theme).rise(1)
                typePills(s, theme).padding(.top, 40).rise(2)
                bedtimeNote(theme)
                if let h = s.heading {
                    VStack(alignment: .leading, spacing: 0) {
                        Rule(theme: theme)
                        Text(h.uppercased()).studio(12, 500, tracking: 1.2).foregroundStyle(theme.ink).padding(.top, 14)
                        VStack(spacing: 0) {
                            ForEach(Array(s.rows.enumerated()), id: \.offset) { i, r in
                                if i > 0 { Rule(theme: theme) }
                                // A lift's row opens How to (li[data-howto]).
                                Button { app.sheet = .howTo(r.name) } label: { row(r, theme).contentShape(Rectangle()) }
                                    .buttonStyle(.studio)
                                    .accessibilityLabel("How to do \(r.name)")
                            }
                        }
                        .padding(.top, 3.5)
                    }
                    .padding(.horizontal, gutter)
                    .padding(.top, 14)
                    .rise(3)
                }
                }
                Spacer(minLength: 120)
            }
            .padding(.top, topInset)
            .background(alignment: .top) {
                // First run keeps the band at full strength in Black too, as the old app's setup screen does.
                BandBackground(color: firstRun ? Tab.train.band : theme.band(.train), paper: theme.paper, solidEnd: topInset + 192, fadeEnd: topInset + 377)
            }
        }
        .scrollIndicators(.hidden)
        .background(theme.paper)
        .overlay(alignment: .bottom) { if firstRun { Colophon(theme: theme).padding(.bottom, 81) } }
    }

    private func segment(_ theme: Theme) -> some View {
        HStack(alignment: .top, spacing: 19.7) {
            ForEach(["Today", "Week"], id: \.self) { w in
                let on = (w == "Week") == app.trainWeek
                // On the full pink of the first run in Black the band colour would vanish: ink there.
                let accent = theme.mode == .black && !firstRun ? theme.accent(.train) : theme.ink
                Button { app.trainWeek = (w == "Week"); app.markFresh() } label: {
                    VStack(alignment: .leading, spacing: 0) {
                        Text(w).studio(12, 500, tracking: 0.24)
                            .foregroundStyle(on ? accent : theme.ink.opacity(0.8))
                        Rectangle().fill(on ? accent : .clear)
                            .frame(height: 2).padding(.top, 4.9)
                    }
                    .fixedSize()
                }
                .buttonStyle(.studio)
            }
        }
        .padding(.leading, gutter)
    }

    private func hero(_ s: TrainScreen, _ theme: Theme) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(s.label.uppercased()).studio(10, 500, tracking: 0.9).foregroundStyle(theme.ink).heroIntro(0)
            Text(s.title).studio(58, 300, tracking: -1.74).foregroundStyle(theme.title(.train))
                .lineLimit(2).padding(.leading, -2).padding(.top, 2.9).heroIntro(1)
            if let big = s.bigMinutes {
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    CountUp(text: big) { Text($0).studio(117, 200, tracking: -7.02) }
                    Text("min").studio(22, 400, tracking: -0.22)
                }
                .foregroundStyle(theme.ink).padding(.leading, -4)
                if let l = s.line { TickLine(theme: theme, tall: l.tall, on: Array(repeating: false, count: l.tall.count), left: l.left, right: l.right).padding(.top, 16) }
            }
            if let c = s.caption {
                Text(c).studio(13, 500).foregroundStyle(theme.ink.opacity(0.88)).padding(.top, 7.8).heroIntro(2)
            }
            PillButton(title: s.button, theme: theme) { app.logStage = .warmup; app.logOpen = true }
                .padding(.top, 48.3).heroIntro(3)
        }
        .padding(.horizontal, gutter)
        .padding(.top, 55.6)
    }

    // MARK: Bedtime

    /// renderBedtimeNote: from 19:00 before a hard day, the bedtime, the forecast, the reasoning
    /// and the offer to be reminded.
    @ViewBuilder private func bedtimeNote(_ theme: Theme) -> some View {
        if let a = app.bedtime {
            TimelineView(.everyMinute) { ctx in
                if let n = BedtimeNote(a, day: app.day, nowMs: ctx.date.timeIntervalSince1970 * 1000, records: app.records) {
                    VStack(alignment: .leading, spacing: 0) {
                        Rule(theme: theme)
                        HStack(alignment: .firstTextBaseline, spacing: 12) {
                            Text(n.time).studio(24, 300, tracking: -0.5).foregroundStyle(theme.ink)
                            if let f = n.forecast { Text(f).studio(13, 500).foregroundStyle(theme.ink.opacity(0.6)) }
                        }
                        .padding(.top, 16)
                        Text(n.text).studio(15, 400).foregroundStyle(theme.ink.opacity(0.88))
                            .fixedSize(horizontal: false, vertical: true).padding(.top, 8)
                        if let at = n.remindAt {
                            Button {
                                Task { app.showToast(await Reminders.shared.turnOnBedtime(app).replacingOccurrences(of: "Reminder set,", with: "Reminder set for \(at),")) }
                            } label: {
                                Text("Remind me at \(at)".uppercased()).studio(11.5, 500, tracking: 1.6).foregroundStyle(theme.ink)
                                    .padding(.horizontal, 18).frame(height: 40)
                                    .overlay(Capsule().strokeBorder(theme.ink.opacity(0.35), lineWidth: 1))
                                    .contentShape(Capsule())
                            }
                            .buttonStyle(.studio)
                            .padding(.top, 14)
                        }
                    }
                    .padding(.horizontal, gutter)
                    .padding(.top, 30)
                }
            }
        }
    }

    // MARK: Week

    private func weekView(_ w: TrainWeek, _ theme: Theme) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                Text("TRAINING \u{00B7} THIS WEEK").studio(11, 500, tracking: 1.32)
                if w.isEmpty {
                    Text("No sets yet.").studio(40, 300, tracking: -1.2).padding(.top, 10)
                    Text("Lift something and this week starts adding up.").studio(14, 500).opacity(0.88).padding(.top, 12)
                } else {
                    HStack(alignment: .lastTextBaseline, spacing: 8) {
                        Text("\(w.sets)").studio(132, 200, tracking: -7.9).fixedSize()
                            .foregroundStyle(theme.mode == .black ? theme.accent(.train) : theme.ink)
                        Text("sets").studio(22, 400, tracking: -0.22).foregroundStyle(theme.mode == .black ? theme.accent(.train) : theme.ink)
                    }
                    .frame(height: 106).padding(.leading, -6).padding(.top, 8)
                    Text(w.insight).studio(14, 500).opacity(0.88).padding(.top, 13)
                    Text("SETS \u{00B7} LAST 14 DAYS").studio(11, 500, tracking: 1.32).opacity(0.7).padding(.top, 29)
                    let hi = max(1, w.bars.max() ?? 1), H: CGFloat = 113
                    HStack(alignment: .bottom, spacing: 3.2) {
                        ForEach(w.bars.indices, id: \.self) { i in
                            Rectangle().fill(i == w.bars.count - 1 ? Tab.train.band : theme.ink)
                                .frame(height: max(3, CGFloat(w.bars[i]) / CGFloat(hi) * H))
                                .frame(maxWidth: .infinity)
                        }
                    }
                    .frame(height: H, alignment: .bottom).padding(.top, 11)
                }
            }
            .foregroundStyle(theme.ink)
            .padding(.horizontal, gutter).padding(.top, 25)
            // The week's count opens the week in review (s2-wkstats).
            .contentShape(Rectangle())
            .onTapGesture { Haptics.play(.tick); app.reviewOpen = true }
            .accessibilityAddTraits(.isButton).accessibilityLabel("Week review")

            Text("Tap a day to change it").studio(16, 500, tracking: -0.3).foregroundStyle(theme.ink)
                .padding(.horizontal, gutter).padding(.top, 58)
            HStack(spacing: 0) {
                ForEach(w.days, id: \.date) { d in
                    VStack(spacing: 10) {
                        Text(d.name).studio(10, 500, tracking: 1.0).foregroundStyle(theme.ink.opacity(d.today ? 1 : 0.7))
                        ZStack {
                            if d.today { Circle().stroke(theme.ink, lineWidth: 1).frame(width: 30, height: 30) }
                            switch d.state {
                            case .done:
                                TickMark().stroke(theme.ink, style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round)).frame(width: 14, height: 14)
                            case .rest where d.kinds.isEmpty:
                                Circle().fill(theme.ink.opacity(0.35)).frame(width: 4, height: 4)
                            default:
                                HStack(spacing: 2) {
                                    ForEach(Array(d.kinds.enumerated()), id: \.offset) { _, k in WeekGlyph(kind: k).frame(width: 12, height: 13) }
                                }
                                .foregroundStyle(theme.ink)
                            }
                        }
                        .frame(height: 30)
                        // The day's Performance score, once a session on it is scored (laid over
                        // the space below, so the strip keeps its height).
                        .overlay(alignment: .bottom) {
                            if let sc = d.score { Text("\(sc)").studio(12, 500).foregroundStyle(theme.ink).fixedSize().offset(y: 22) }
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .contentShape(Rectangle())
                    .onTapGesture { app.tab = .build; app.buildPage = .program }
                }
            }
            .padding(.horizontal, gutter).padding(.top, 14)

            VStack(spacing: 0) {
                Rule(theme: theme)
                Button { app.tab = .track; app.trackView = "history" } label: {
                    HStack {
                        Text(w.statsLine).studio(20, 500, tracking: -0.4).lineLimit(1).minimumScaleFactor(0.8)
                        Spacer()
                        ForwardChevron().stroke(theme.ink, style: StrokeStyle(lineWidth: 1.8, lineCap: .round, lineJoin: .round)).frame(width: 18, height: 18)
                    }
                    .foregroundStyle(theme.ink).frame(height: 56).contentShape(Rectangle())
                }
                .buttonStyle(.studio)
                Rule(theme: theme)
                Rule(theme: theme).padding(.top, 36)
                Button { app.tab = .build; app.buildPage = .block } label: {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("Weekly focus").studio(28, 400, tracking: -1.1)
                            Spacer()
                            ForwardChevron().stroke(theme.ink, style: StrokeStyle(lineWidth: 1.8, lineCap: .round, lineJoin: .round)).frame(width: 18, height: 18)
                        }
                        HStack(spacing: 12) {
                            VStack(alignment: .leading, spacing: 6) {
                                Text(w.focusTitle).studio(14, 500)
                                HStack(spacing: 4) {
                                    ForEach(0..<max(w.planned, 1), id: \.self) { q in
                                        Capsule().fill(theme.ink.opacity(q < w.done ? 1 : 0.2)).frame(height: 4)
                                    }
                                }
                            }
                            Text("\(w.done)/\(w.planned)").studio(14, 500)
                        }
                    }
                    .foregroundStyle(theme.ink).padding(.vertical, 14).contentShape(Rectangle())
                }
                .buttonStyle(.studio)
            }
            .padding(.horizontal, gutter).padding(.top, 40)
        }
    }

    private func typePills(_ s: TrainScreen, _ theme: Theme) -> some View {
        HStack(spacing: 6) {
            ForEach([("strength", "Strength"), ("run", "Run"), ("mobility", "Mobility")], id: \.0) { type, label in
                let on = type == s.sessionType
                HStack(spacing: 7) {
                    TypeIcon(type: type).frame(width: 18, height: 18)
                    Text(label).studio(15, 500)
                }
                .foregroundStyle(on ? theme.paper : theme.ink)
                .padding(.horizontal, 14)
                .frame(height: 40)
                .background(Capsule().fill(on ? theme.ink : .clear))
                .overlay(Capsule().strokeBorder(on ? theme.ink : theme.line, lineWidth: 1))
            }
        }
        .padding(.leading, gutter)
    }

    private func row(_ r: TrainScreen.Row, _ theme: Theme) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Text(r.name).studio(20, 500).lineSpacing(0.8).foregroundStyle(theme.ink)
                .frame(maxWidth: .infinity, alignment: .leading)
            VStack(alignment: .trailing, spacing: 0) {
                Text(r.dose).studio(16, 500).foregroundStyle(theme.ink)
                if let sub = r.sub { Text(sub).studio(12, 500).foregroundStyle(theme.ink.opacity(0.65)).padding(.top, 0.6) }
            }
            .padding(.top, 3)
            .fixedSize()
        }
        .padding(.top, 14)
        .padding(.bottom, 14)
    }
}

/// One line of ticks under a big number: a tall tick starts each part, ink up to what is done.
struct TickLine: View {
    let theme: Theme
    let tall: [Bool]
    let on: [Bool]
    var left: String? = nil
    var right: String? = nil
    var body: some View {
        VStack(spacing: 8) {
            HStack(alignment: .bottom, spacing: 0) {
                ForEach(Array(tall.enumerated()), id: \.offset) { i, t in
                    if i > 0 { Spacer(minLength: 0) }
                    Rectangle().fill(theme.ink).frame(width: 1.5, height: t ? 22 : 12).opacity(on[i] ? 1 : 0.22)
                }
            }
            .frame(height: 22)
            if left != nil || right != nil {
                HStack {
                    Text((left ?? "").uppercased()); Spacer(); Text((right ?? "").uppercased())
                }
                .studio11dim(theme)
            }
        }
    }
}

extension View {
    func studio11dim(_ theme: Theme) -> some View {
        self.font(Inter.font(11, 500)).tracking(1.32).foregroundStyle(theme.dim)
    }
}

/// The week strip's marks: a kettlebell for a lift (and a game), a runner for a run, the arc for mobility.
struct WeekGlyph: View {
    let kind: String
    var body: some View {
        Canvas { ctx, size in
            let s = size.width / 12
            let shade = GraphicsContext.Shading.foreground
            switch kind {
            case "run":
                ctx.fill(Path(ellipseIn: CGRect(x: 6.6 * s, y: 0, width: 2.8 * s, height: 2.8 * s)), with: shade)
                var p = Path()
                p.move(to: CGPoint(x: 2 * s, y: 6 * s)); p.addLine(to: CGPoint(x: 4.5 * s, y: 4.2 * s)); p.addLine(to: CGPoint(x: 7.5 * s, y: 4.2 * s))
                p.addLine(to: CGPoint(x: 9.5 * s, y: 6.5 * s))
                p.move(to: CGPoint(x: 6.5 * s, y: 4.5 * s)); p.addLine(to: CGPoint(x: 5.5 * s, y: 8 * s)); p.addLine(to: CGPoint(x: 8 * s, y: 9.5 * s)); p.addLine(to: CGPoint(x: 8 * s, y: 12.5 * s))
                p.move(to: CGPoint(x: 5.5 * s, y: 8 * s)); p.addLine(to: CGPoint(x: 3.2 * s, y: 12.5 * s))
                ctx.stroke(p, with: shade, style: StrokeStyle(lineWidth: 1.6 * s, lineCap: .round, lineJoin: .round))
            case "mobility":
                var p = Path()
                p.move(to: CGPoint(x: 1.5 * s, y: 12 * s)); p.addLine(to: CGPoint(x: 1.5 * s, y: 3 * s))
                p.addArc(center: CGPoint(x: 1.5 * s, y: 12 * s), radius: 9 * s, startAngle: .degrees(270), endAngle: .degrees(0), clockwise: false)
                p.closeSubpath()
                ctx.fill(p, with: shade)
            default:
                ctx.stroke(Path(roundedRect: CGRect(x: 2.2 * s, y: 0.8 * s, width: 7.6 * s, height: 5 * s), cornerRadius: 2 * s), with: shade, lineWidth: 1.6 * s)
                ctx.fill(Path(ellipseIn: CGRect(x: 1.5 * s, y: 3.6 * s, width: 9 * s, height: 9 * s)), with: shade)
            }
        }
    }
}

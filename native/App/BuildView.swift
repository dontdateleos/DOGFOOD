import SwiftUI
import AppCore
import Engine
import StoreCore

/* Plan (Tab.build; the tab was called Build): one page. The block on the band (the week you are in,
   what is next, Plan my week), every session of the block as a tile, and Goal, Skill and Weight as
   small cards that open in place; every skill and the mobility test open under them. Injuries live
   on Recover, muscles and bests on Progress. Numbers and words come from AppCore's BuildScreen,
   PlanBoard, PlanTiles and BlockPage (PlanFront.swift). */
struct BuildView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.tabPeek) private var peek
    let topInset: CGFloat
    @State private var barTip: Int? = nil
    /// The small card opened in place: goal, skill or weight (-PMScreen planlow: Weight).
    @State private var open: String? = MotionShots.screen == "planlow" ? "weight" : nil

    var body: some View {
        let theme = app.theme
        let s = app.buildModel(peek: peek)
        Group {
            switch app.buildPage {
            case .block: BlockPageView(topInset: topInset)
            case .skills(let c): SkillPageView(category: c, topInset: topInset)
            case .goal: goalPage(s, theme)
            default: main(s, theme)
            }
        }
        .task(id: "\(app.day.today)|\(app.recordsVersion)|\(app.modelsTick)|\(peek)") {
            // What the tab keeps as it is drawn: the block it is on (blockConfig). Only from a model
            // of the records as they are, and as the app's own change.
            guard !peek, let s = app.currentModel("build", as: BuildScreen.self) else { return }
            let w = s.writes.filter { app.records[$0.key] != $0.value }
            if !w.isEmpty { app.write(w, quiet: true) }
        }
        .fullScreenCover(isPresented: Binding(get: { app.buildPage == .program }, set: { if !$0 { app.buildPage = nil } })) {
            ProgramView().keyboardDone().environment(app)
        }
        .fullScreenCover(isPresented: Binding(get: { app.buildPage == .goals }, set: { if !$0 { app.buildPage = nil } })) {
            GoalsView().keyboardDone().toastsOver(app).environment(app)
        }
        // A next target or a skill that asks for another week: the replan is read first.
        .replanCover(app, host: .plan)
        // The guide covers the tab bar, as the old app's #s3guide does.
        .fullScreenCover(isPresented: Binding(get: { app.buildPage == .guide }, set: { if !$0 { app.buildPage = nil } })) {
            GuideView(topInset: 0).environment(app)
        }
    }

    private func main(_ s: BuildScreen, _ theme: Theme) -> some View {
        let b = s.board, on = theme.on(.build)
        let mainGoal = b.goals.first
        return GeometryReader { geo in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    let pt = PlanTiles(screen: s, records: app.records)
                    VStack(alignment: .leading, spacing: 0) {
                        TabHeader(theme: on, tab: .build) { DateWords(line: app.day.dateLine, theme: on) }
                        planHero(s, on).rise(1)
                    }
                    .tabTop(theme, .build, inset: topInset)
                    front(s, pt, theme).rise(2)
                    Spacer(minLength: 28)
                    Colophon(theme: theme).padding(.bottom, 80)
                }
                .frame(minHeight: geo.size.height - topInset, alignment: .top)
                .padding(.top, topInset)
            }
            .overlay(alignment: .top) { StatusBarStrip(color: theme.band(.build), height: topInset) }
            .scrollIndicators(.hidden).contourScroll()
            // Pull down: Apple Health, the coach and the backup checked now.
            .refreshable { await NativeBridge.pullRefresh(app) }
        }
        .background(theme.paper)
        .onAppear {
            guard !MotionShots.still && !peek else { return }
            app.checkGoals()
            if let g = mainGoal, let f = g.finish { app.celebrateFinish(f, title: g.title) }
        }
        .fullScreenCover(isPresented: Binding(get: { app.planAssessing }, set: { app.planAssessing = $0 })) {
            MobilityAssessmentView { app.planAssessing = false }.keyboardDone().environment(app)
        }
    }

    // MARK: the front

    /// On the band: a dated race (the question the week after it, the countdown before it), else the block.
    @ViewBuilder private func planHero(_ s: BuildScreen, _ theme: Theme) -> some View {
        let race = planRace
        if let ask = race.ask {
            RaceAskHero(ask: ask, theme: theme)
        } else if let rc = race.countdown {
            raceHero(rc, s.board, theme)
        } else {
            blockHero(s, theme)
        }
    }

    /// The race, the days to go, the day and the estimate. A tap opens the goal.
    private func raceHero(_ rc: RaceCountdown, _ b: PlanBoard, _ theme: Theme) -> some View {
        BandHero(theme: theme, label: rc.name, figure: rc.figure, beside: rc.beside, words: rc.days == 0, line: rc.line,
                 spoken: rc.days == 0 ? "\(rc.name), today" : "\(rc.name), \(rc.days) \(rc.beside ?? "days") to go") { overviewActions(b, theme) }
            .contentShape(Rectangle())
            .onTapGesture { Haptics.play(.tap); app.buildPage = .goal }
            .accessibilityElement(children: .contain)
            .accessibilityAction(named: "Open the goal") { app.buildPage = .goal }
    }

    /// The race and the long run, worked out once for the hero, the chart and the goal's page.
    private var planRace: PlanRace { app.model("planrace", peek: peek) { PlanRace(day: $0.day, records: $0.records, content: $0.content) } }
    private var blockPage: BlockPage { app.model("blockpage", peek: peek) { BlockPage(day: $0.day, records: $0.records, content: $0.content) } }

    /// The week of the block as the figure, and what is next (no race ahead).
    @ViewBuilder private func blockHero(_ s: BuildScreen, _ theme: Theme) -> some View {
        let b = s.board, p = blockPage
        let name = s.block.map { $0.name.isEmpty ? "Block" : $0.type == "coach" || $0.name.lowercased().hasSuffix("block") ? $0.name : $0.name + " block" }
        Group {
            if let bl = s.block, let name {
                BandHero(theme: theme, label: name + " \u{00B7} week", figure: "\(bl.week)", beside: "/ \(bl.length)",
                         line: p.ring.next.map { "Next: \($0.title), \(Self.dayWord($0.day))." } ?? "The sessions show once the week is planned.",
                         spoken: "\(name), week \(bl.week) of \(bl.length)") { overviewActions(b, theme) }
            } else {
                BandHero(theme: theme, label: "Block", figure: "Not started", words: true, line: "Set a goal and Plan builds the weeks.") { overviewActions(b, theme) }
            }
        }
        // The figure opens the block's page; the pills keep their own taps.
        .contentShape(Rectangle())
        .onTapGesture { Haptics.play(.tap); app.buildPage = .block }
        .accessibilityElement(children: .contain)
        .accessibilityAction(named: "Open the block") { app.buildPage = .block }
    }

    @ViewBuilder private func overviewActions(_ b: PlanBoard, _ theme: Theme) -> some View {
        PillButton(title: "Plan my week", theme: theme) { app.sheet = .planWeek }
        if b.goals.isEmpty { OutlinePill(title: "Set a goal", theme: theme) { app.buildPage = .goals } }
    }

    /// "Today" and "Tomorrow" small inside a sentence; a weekday keeps its capital.
    static func dayWord(_ d: String) -> String { d == "Today" || d == "Tomorrow" ? d.lowercased() : d }
    /// "−0.3 in 30 days" as a sentence.
    static func sentence(_ s: String) -> String { (s.prefix(1).uppercased() + s.dropFirst()) + "." }

    /// Under the band: the race's weeks when one leads, the block session by session, Goal, Skill
    /// and Weight as small cards that open in place, every skill when asked for, the body guide.
    @ViewBuilder private func front(_ s: BuildScreen, _ pt: PlanTiles, _ theme: Theme) -> some View {
        let race = planRace, p = blockPage, b = s.board
        VStack(alignment: .leading, spacing: 8) {
            if let ask = race.ask {
                RaceAskForm(ask: ask, theme: theme).padding(.bottom, 14)
            } else if let rc = race.countdown, !rc.weeks.isEmpty {
                RaceWeeksChart(rc: rc, theme: theme).padding(.bottom, 14)
            }
            if let t = race.soon {
                NoteCard(kicker: t.kicker, headline: app.units.dose(t.headline), theme: theme, id: "race-soon") {
                    NotePill(title: "Change the goal", theme: theme, filled: true) { Haptics.play(.tap); app.buildPage = .goals }
                    NotePill(title: "Keep it", theme: theme) { Haptics.play(.tap); withAnimation(Motion.collapse.animation) { app.write(t.keep) } }
                }
                .padding(.bottom, 14)
            }
            if !p.ring.marks.isEmpty { blockCard(p, theme) }
            if let k = open { opened(k, b, pt, theme) } else {
                HStack(spacing: 8) { ForEach(PlanTiles.smalls(board: b, tiles: pt), id: \.key) { small($0, theme) } }.fixedSize(horizontal: false, vertical: true)
            }
            if let n = p.next, open == nil { nextBlock(n, theme) }
            if app.planTab == 1 { allSkills(b, theme).padding(.top, 14) }
            VStack(spacing: 0) {
                ChevronRow(theme: theme, title: "Body guide", sub: "Every muscle, and how to train it", subOpacity: 0.85) { app.buildPage = .guide }
                Rule(theme: theme)
            }
            .padding(.top, 14)
        }
        .padding(.horizontal, gutter).padding(.top, BandMetrics.gap - 16)
    }

    /// What follows this block: its name, when it starts, what it trains. Nothing to tap.
    private func nextBlock(_ n: BlockPage.Next, _ theme: Theme) -> some View {
        let c = theme.card(lead: false)
        return VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Text("NEXT BLOCK").studio(11, 500, tracking: 1.32)
                Spacer(minLength: 8)
                Text(n.starts.uppercased()).studio(11, 500, tracking: 1.1).opacity(0.7)
            }
            Text(n.label).studio(24, 400, tracking: -0.4).padding(.top, 12)
            if !n.focus.isEmpty { Text(n.focus).studio(13, 500).opacity(0.8).fixedSize(horizontal: false, vertical: true).padding(.top, 5) }
        }
        .foregroundStyle(c.words)
        .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 18).padding(.vertical, 18)
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(c.ground).aboveLines(corner: 22))
        .accessibilityElement(children: .combine)
    }

    /// Every session of the block as a tile, week by week: done in ink, the next one in the accent,
    /// a missed one as an outline, the ones ahead grey. A tap opens the block.
    private func blockCard(_ p: BlockPage, _ theme: Theme) -> some View {
        let weeks = p.tiles
        let across = BlockPage.across(weeks.map { $0.marks.count }.max() ?? 0)
        let gap: CGFloat = 3
        return Button { Haptics.play(.tap); app.buildPage = .block } label: {
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Text("YOUR BLOCK").studio(11, 500, tracking: 0.99)
                    Spacer(minLength: 8)
                    Text(p.tilesNote.uppercased()).studio(11, 500, tracking: 0.99).opacity(0.7)
                }
                GeometryReader { g in
                    let n = CGFloat(max(weeks.count, 1))
                    let colGap: CGFloat = weeks.count > 5 ? 6 : 10
                    let w = (g.size.width - colGap * (n - 1)) / n
                    let side = max(6, (w - gap * CGFloat(across - 1)) / CGFloat(across))
                    HStack(alignment: .top, spacing: colGap) {
                        ForEach(Array(weeks.enumerated()), id: \.offset) { _, wk in
                            VStack(alignment: .leading, spacing: 0) {
                                tiles(wk.marks, across: across, side: side, gap: gap, theme)
                                    .frame(height: Self.tilesHeight(weeks, across: across, side: side, gap: gap), alignment: .top)
                                Text(wk.top).studio(11.5, 500).lineLimit(1).minimumScaleFactor(0.6).padding(.top, 10)
                                Text(wk.foot).studio(10.5, wk.now ? 500 : 400).opacity(wk.now ? 1 : 0.6).lineLimit(1).minimumScaleFactor(0.6).padding(.top, 2)
                            }
                            .frame(width: w, alignment: .leading)
                        }
                    }
                }
                .frame(height: Self.blockHeight(weeks, across: across))
                .padding(.top, 14)
            }
            .foregroundStyle(theme.ink)
            .padding(.horizontal, 18).padding(.top, 18).padding(.bottom, 16)
            .modifier(TileGround(theme: theme))
            .contentShape(Rectangle())
        }
        .buttonStyle(.studio)
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel("Your block, \(p.tilesNote). " + weeks.map(\.spoken).joined(separator: ". "))
        .accessibilityHint("Opens the block")
    }

    /// The tallest week's tiles, for a card whose width is not known yet (a 346 pt card is the guide).
    private static func blockHeight(_ weeks: [BlockPage.WeekTiles], across: Int) -> CGFloat {
        let n = CGFloat(max(weeks.count, 1)), colGap: CGFloat = weeks.count > 5 ? 6 : 10
        let w = (UIScreen.main.bounds.width - 2 * gutter - 36 - colGap * (n - 1)) / n
        let side = max(6, (w - 3 * CGFloat(across - 1)) / CGFloat(across))
        return tilesHeight(weeks, across: across, side: side, gap: 3) + 10 + 15 + 2 + 14
    }
    private static func tilesHeight(_ weeks: [BlockPage.WeekTiles], across: Int, side: CGFloat, gap: CGFloat) -> CGFloat {
        let rows = CGFloat(((weeks.map { $0.marks.count }.max() ?? 0) + across - 1) / across)
        return max(side, rows * side + max(0, rows - 1) * gap)
    }

    private func tiles(_ marks: [BlockRing.Mark], across: Int, side: CGFloat, gap: CGFloat, _ theme: Theme) -> some View {
        let rows: [[BlockRing.Mark]] = stride(from: 0, to: marks.count, by: across).map { Array(marks[$0..<min($0 + across, marks.count)]) }
        return VStack(alignment: .leading, spacing: gap) {
            ForEach(Array(rows.enumerated()), id: \.offset) { r, row in
                HStack(spacing: gap) {
                    ForEach(row.indices, id: \.self) { c in
                        SessionTile(mark: row[c], place: r * across + c, theme: theme).frame(width: side, height: side)
                    }
                }
            }
        }
    }

    /// Goal, Skill or Weight: one figure; a tap opens it in place.
    private func small(_ c: PlanTiles.Small, _ theme: Theme) -> some View {
        Button { Haptics.play(.tap); withAnimation(Motion.collapse.animation) { open = c.key } } label: {
            VStack(alignment: .leading, spacing: 0) {
                Text(c.label.uppercased()).studio(11, 500, tracking: 0.99).lineLimit(1).minimumScaleFactor(0.6)
                Text(c.figure).studio(27, 300, tracking: -1.2).lineLimit(1).minimumScaleFactor(0.5).padding(.top, 14)
                Text(app.units.dose(c.of)).studio(12, 500).opacity(0.7).lineLimit(1).minimumScaleFactor(0.7).padding(.top, 3)
            }
            .foregroundStyle(theme.ink)
            .padding(.horizontal, 14).padding(.top, 18).padding(.bottom, 16)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .modifier(TileGround(theme: theme))
            .contentShape(Rectangle())
        }
        .buttonStyle(.studio)
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel(c.spoken)
        .accessibilityHint("Shows more")
    }

    /// One of the three opened in place: a headline, a line or two, one button and one more way on.
    private func opened(_ key: String, _ b: PlanBoard, _ pt: PlanTiles, _ theme: Theme) -> some View {
        let o = PlanTiles.opened(key, board: b, tiles: pt), l = theme.lit
        return VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(o.label.uppercased()).studio(11, 500, tracking: 0.99).accessibilityAddTraits(.isHeader)
                Spacer()
                Button { withAnimation(Motion.collapse.animation) { open = nil } } label: {
                    Text("BACK").studio(11, 500, tracking: 0.99).underline().tapArea(16)
                }
                .buttonStyle(.studio).accessibilityLabel("Back")
            }
            Text(app.units.dose(o.headline)).studio(38, 300, tracking: -1.7).lineLimit(1).minimumScaleFactor(0.5).padding(.top, 8).padding(.leading, -2)
            ForEach(Array(o.lines.enumerated()), id: \.offset) { _, t in
                Text(app.units.dose(t)).studio(13.5, 500).opacity(0.85).fixedSize(horizontal: false, vertical: true).padding(.top, 6)
            }
            if key == "weight", pt.weights.count >= 2 { weightLine(pt.weights, l.words).frame(height: 54).padding(.top, 16) }
            HStack(spacing: 16) {
                Button { act(key, b) } label: {
                    Text(o.button.uppercased()).studio(11, 500, tracking: 1.2).foregroundStyle(l.onButton)
                        .padding(.horizontal, 18).frame(height: 34).background(Capsule().fill(l.button)).tapArea(5)
                }
                .buttonStyle(.studioPill).accessibilityLabel(o.button)
                Spacer(minLength: 0)
                if let link = o.link {
                    Button { more(key) } label: { Text(link.uppercased()).studio(11, 500, tracking: 0.99).underline().tapArea(14) }
                        .buttonStyle(.studio).accessibilityLabel(link)
                }
            }
            .padding(.top, 18)
        }
        .foregroundStyle(l.words)
        .padding(.horizontal, 18).padding(.top, 20).padding(.bottom, 18)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(l.ground).aboveLines(corner: 22))
    }

    /// The opened card's button.
    private func act(_ key: String, _ b: PlanBoard) {
        switch key {
        case "skill":
            if let k = b.skills.first { practise(k) } else if let sl = b.slots.first { openSkill(sl.category, nil) }
        case "weight": app.pushTrack("metric:weight")
        default: app.goalChange = true; app.buildPage = .goals
        }
    }

    /// Its second way on: the goal's own page, every skill, the measurements.
    private func more(_ key: String) {
        switch key {
        case "skill": withAnimation(Motion.collapse.animation) { app.planTab = app.planTab == 1 ? 0 : 1 }
        case "weight": app.settingsPath = ["devices", "bodymetrics"]; app.settingsOpen = true
        default: app.buildPage = .goal
        }
    }

    /// Every skill: a card per ladder (where you are, the bar, the next step, Practise), the
    /// mobility test, and room for more.
    private func allSkills(_ b: PlanBoard, _ theme: Theme) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(b.skills, id: \.key) { k in skillCard(k, theme) }
            VStack(spacing: 0) {
                ForEach(b.tests, id: \.key) { t in
                    VStack(spacing: 0) {
                        Rule(theme: theme)
                        HStack(spacing: 10) {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(t.title.uppercased()).studio(11, 500, tracking: 1.0)
                                Text(app.units.dose(t.sub)).studio(13, 500).opacity(0.85).lineLimit(2)
                            }
                            Spacer(minLength: 8)
                            OutlinePill(title: t.value, theme: theme) { app.planAssessing = true }
                        }
                        .foregroundStyle(theme.ink).padding(.vertical, 12)
                    }
                }
                ForEach(b.slots, id: \.category) { sl in
                    ChevronRow(theme: theme, title: sl.title, sub: sl.sub, height: 60, subSize: 13, subWeight: 500, subOpacity: 0.85) {
                        openSkill(sl.category, nil)
                    }
                }
            }
        }
    }

    /// A skill as a hairline row: the kind, the name and level, the bar, the next step, Practise.
    private func skillCard(_ k: PlanBoard.Skill, _ theme: Theme) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Rule(theme: theme)
            Text(k.category == "exercise" ? "STRENGTH" : "MOBILITY").micro().opacity(theme.labelOpacity).padding(.top, 14)
            HStack(alignment: .firstTextBaseline) {
                Text(k.label).studio(24, 300, tracking: -0.5).lineLimit(1).minimumScaleFactor(0.7)
                Spacer(minLength: 8)
                Text(k.level).studio(30, 200, tracking: -0.8)
            }
            .padding(.top, 4)
            meter(k.fill, theme).padding(.top, 10)
            Text(app.units.dose(k.next)).studio(13, 500).opacity(0.85).fixedSize(horizontal: false, vertical: true).padding(.top, 9)
            if let f = k.forecast { Text(f + ".").studio(13, 500).opacity(0.85).padding(.top, 3) }
            PillButton(title: "Practise", theme: theme, size: .compact) { practise(k) }.padding(.top, 12)
        }
        .foregroundStyle(theme.ink).padding(.bottom, 16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
    }

    /// The weigh-ins as a thin line, low to high across the card.
    private func weightLine(_ v: [Double], _ ink: Color) -> some View {
        let lo = v.min() ?? 0, hi = v.max() ?? 1, span = max(hi - lo, 0.5)
        return GeometryReader { g in
            Path { p in
                for (i, x) in v.enumerated() {
                    let pt = CGPoint(x: g.size.width * CGFloat(i) / CGFloat(max(v.count - 1, 1)),
                                     y: g.size.height * (1 - CGFloat((x - lo) / span)))
                    if i == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
                }
            }
            .stroke(ink, style: StrokeStyle(lineWidth: 1.8, lineCap: .round, lineJoin: .round))
        }
        .accessibilityHidden(true)
    }

    /// The goal tile's page: the main goal as before (figure, bar, trend or finish line), then the others.
    private func goalPage(_ s: BuildScreen, _ theme: Theme) -> some View {
        let b = s.board
        let long = planRace.longRun
        return BigPage(theme: theme, band: Tab.build.band, title: "Goal", topInset: topInset, back: { app.buildPage = nil }, scrollTo: LongRunSection.shotScroll) {
            if let g = b.goals.first { goalHero(g, s, theme, top: 50) } else { noGoal(theme) }
            // Running on the plan: this week's long run and the most next week's should be.
            if let long { LongRunSection(lr: long, theme: theme).padding(.horizontal, gutter).id("longrun") }
            goalsSection(b, hasHero: true, theme).padding(.horizontal, gutter)
        }
    }

    // MARK: Plan's sections

    /// "01  GOALS" with a link on the right, as Progress heads its groups.
    private func head(_ n: Int, _ title: String, link: String? = nil, _ theme: Theme, action: (() -> Void)? = nil) -> some View {
        HStack(spacing: 18) {
            Text(title.uppercased()).studio(11, 500, tracking: 1.32)
            Spacer(minLength: 8)
            if let link, let action {
                Button(action: action) {
                    Text(link.uppercased() + " \u{203A}").studio(11, 500, tracking: 1.1)
                        .padding(.vertical, 14).padding(.horizontal, 6).contentShape(Rectangle()).padding(.vertical, -14).padding(.horizontal, -6)
                }
                .buttonStyle(.studio).accessibilityLabel("\(link) \(title.lowercased())")
            }
        }
        .foregroundStyle(theme.ink).padding(.top, 44).padding(.bottom, 13)
    }

    /// A thin bar: the track at 20 %, the fill in ink.
    private func meter(_ f: Double, _ theme: Theme, width: CGFloat? = nil) -> some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                Capsule().fill(theme.ink.opacity(0.16))
                Capsule().fill(theme.ink).frame(width: max(5, g.size.width * max(0, min(1, f))))
            }
        }
        .frame(width: width, height: 6)
    }

    /// The main goal as the tab's figure: where you are, how close, and the trend as bars. Once
    /// reached, the finish line instead: when, the next targets on offer, and the pace to the next.
    private func goalHero(_ g: PlanBoard.Goal, _ s: BuildScreen, _ theme: Theme, top: CGFloat = 78) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("\(g.role) goal \u{00B7} \(g.title)".uppercased()).studio(11, 500, tracking: 1.32).foregroundStyle(theme.ink).lineLimit(1).heroIntro(0)
            if let f = g.finish {
                finishLine(f, theme)
            } else if let fig = g.figure {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    CountUp(text: fig) { Text($0).studio(fig.count > 6 ? 76 : fig.count > 5 ? 92 : 112, 200, tracking: -6.5).fixedSize() }
                    if let u = g.unit { Text(u).studio(24, 400) }
                }
                .frame(height: 92)
                .foregroundStyle(theme.ink)
                .padding(.leading, -5).padding(.top, 8).heroIntro(1)
            } else {
                Text("No number yet.").studio(40, 300, tracking: -1.2).foregroundStyle(theme.ink).padding(.top, 10).heroIntro(1)
            }
            if g.finish == nil {
                Text(g.what.uppercased()).studio(11, 500, tracking: 1.1).foregroundStyle(theme.ink.opacity(0.75)).padding(.top, 6).heroIntro(1)
                if let f = g.fill { meter(f, theme).padding(.top, 12).heroIntro(2) }
                Text(g.line).studio(14, 500).foregroundStyle(theme.ink.opacity(0.88)).fixedSize(horizontal: false, vertical: true).padding(.top, 13).heroIntro(2)
            }
            if g.history.count >= 2 {
                Text(g.target != nil ? "LAST \(g.history.count) \u{00B7} GOAL LINE" : "LAST \(g.history.count)").studio(11, 500, tracking: 1.32)
                    .foregroundStyle(theme.ink.opacity(0.7)).padding(.top, 29).heroIntro(3)
                trendBars(g.history, target: g.target, unit: g.unit ?? "", theme).padding(.top, 11)
            }
        }
        .padding(.horizontal, gutter).padding(.top, top)
    }

    /// "🎉 Goal reached", when and how long it took, a chip for each next target and Other (the
    /// goal editor), then how far the bigger one is at the current pace.
    @ViewBuilder
    private func finishLine(_ f: PlanBoard.Finish, _ theme: Theme) -> some View {
        Text(f.title).studio(40, 300, tracking: -1.2).foregroundStyle(theme.ink).padding(.top, 10).heroIntro(1)
        Text(f.line).studio(14, 500).foregroundStyle(theme.ink.opacity(0.88)).fixedSize(horizontal: false, vertical: true).padding(.top, 12).heroIntro(1)
        Text("NEXT TARGET").studio(11, 500, tracking: 1.32).foregroundStyle(theme.ink.opacity(0.7)).padding(.top, 24).heroIntro(2)
        HStack(spacing: 8) {
            ForEach(f.chips, id: \.label) { c in
                QuickChip(label: c.label, theme: theme) { pickNext(c, f) }.accessibilityHint(c.sub)
            }
            QuickChip(label: "Other", theme: theme) { app.buildPage = .goals }
        }
        .padding(.top, 10).heroIntro(2)
        if let fc = f.forecast {
            Text(fc).studio(13, 500).foregroundStyle(theme.ink.opacity(0.85)).fixedSize(horizontal: false, vertical: true).padding(.top, 12).heroIntro(2)
        }
    }

    /// A next target picked: saved as the main goal's new target (the old one kept on the goal).
    private func pickNext(_ c: PlanBoard.Next, _ f: PlanBoard.Finish) {
        let r = GoalSave.nextTarget(c, reachedOn: f.reachedOn, day: app.day, records: app.records, content: app.content)
        if r.refused { Haptics.play(.error); return }
        Haptics.play(.success)
        app.saveGoals(r)
    }

    /// No goal saved yet: the way in, in place of the figure.
    private func noGoal(_ theme: Theme) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("GOAL").studio(11, 500, tracking: 1.32)
            Text("No goal yet.").studio(40, 300, tracking: -1.2).padding(.top, 10)
            Text("Set one and Plan shows how close you are, with a date once the trend allows.").studio(14, 500).opacity(0.88)
                .fixedSize(horizontal: false, vertical: true).padding(.top, 12)
            PillButton(title: "Set a goal", theme: theme) { app.buildPage = .goals }.padding(.top, 18)
        }
        .foregroundStyle(theme.ink).padding(.horizontal, gutter).padding(.top, 86)
    }

    /// The goal's figure over time, from 0, the last in the band's colour, with the target dashed.
    private func trendBars(_ v: [Double], target: Double?, unit: String, _ theme: Theme) -> some View {
        let hi = max(target ?? 0, v.max() ?? 1) * 1.06, H: CGFloat = 104
        return ZStack(alignment: .bottomLeading) {
            HStack(alignment: .bottom, spacing: 3.2) {
                ForEach(v.indices, id: \.self) { i in
                    let h = max(3, CGFloat(v[i] / hi) * H)
                    Rectangle().fill(theme.bar(.build, now: i == v.count - 1))
                        .frame(height: h).frame(maxWidth: .infinity)
                        .growBar(i, of: v.count * 2)
                        .frame(height: H, alignment: .bottom)
                        .barTip(TrackScreen.oneText(v[i]) + " " + unit, index: i, selected: $barTip, dip: H - h + min(h, 40) - 4)
                }
            }
            if let t = target {
                // The goal line, dashed ink on a paper halo so it reads over the bars too.
                ZStack {
                    Rectangle().fill(theme.paper).frame(height: 3)
                    Rectangle().fill(.clear).frame(height: 1.5)
                        .overlay(Line().stroke(theme.ink, style: StrokeStyle(lineWidth: 1.5, dash: [5, 3])))
                }
                .frame(height: 3).offset(y: -CGFloat(t / hi) * H + 1.5)
                .allowsHitTesting(false).accessibilityHidden(true)
            }
        }
        .frame(height: H, alignment: .bottom)
        .barTipSpace()
    }

    private func goalsSection(_ b: PlanBoard, hasHero: Bool, _ theme: Theme) -> some View {
        let rest = hasHero ? Array(b.goals.dropFirst()) : b.goals
        return VStack(alignment: .leading, spacing: 0) {
            head(1, "Goals", link: b.goals.isEmpty ? "Set" : "Edit", theme) { app.buildPage = .goals }
            ForEach(Array(rest.enumerated()), id: \.offset) { _, g in
                Button { app.buildPage = .goals } label: {
                    VStack(alignment: .leading, spacing: 0) {
                        Rule(theme: theme)
                        HStack(alignment: .firstTextBaseline) {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(g.role.uppercased() + " \u{00B7} " + g.what.uppercased()).studio(10, 500, tracking: 1.0).opacity(0.75)
                                Text(g.title).studio(16, 500, tracking: -0.3)
                            }
                            Spacer(minLength: 8)
                            if let f = g.figure {
                                HStack(alignment: .firstTextBaseline, spacing: 3) {
                                    Text(f).studio(24, 400, tracking: -0.5)
                                    if let u = g.unit { Text(u).studio(12, 500) }
                                }
                            }
                        }
                        .padding(.top, 14)
                        if let f = g.fill { meter(f, theme).padding(.top, 10) }
                        Text(g.line).studio(13, 500).opacity(0.85).fixedSize(horizontal: false, vertical: true).padding(.top, 8).padding(.bottom, 14)
                    }
                    .foregroundStyle(theme.ink).contentShape(Rectangle())
                }
                .buttonStyle(.studio)
            }
            if hasHero && rest.isEmpty {
                Rule(theme: theme)
                Text("One goal, shown above. You can add two more.").studio(13, 500).foregroundStyle(theme.ink.opacity(0.85)).padding(.vertical, 14)
            }
            Rule(theme: theme)
        }
    }

    /// Practise: a mobility skill opens the stretch log on today's practice with the current rung's
    /// drill and dose (so it counts toward the week's minutes); a strength skill, or a day with no
    /// safe slot for it, opens the ladder.
    private func practise(_ k: PlanBoard.Skill) {
        let today: String = app.day.today
        let row: JSONObject? = SkillPractice.row(skill: k.key, category: k.category, records: app.records, today: today, content: app.content)
        let slot: String? = SkillPractice.slot(records: app.records, today: today)
        if let row, let slot {
            app.stretchSeed = row
            app.openLog(date: today, slot: slot, type: "mobility")
        } else {
            openSkill(k.category, k.key)
        }
    }

    private func openSkill(_ category: String, _ key: String?) {
        app.skillFromPlan = true
        app.skillOpen = key
        app.buildPage = .skills(category)
    }

}

/// A straight line across the middle of its frame.
private struct Line: Shape {
    func path(in r: CGRect) -> Path { var p = Path(); p.move(to: CGPoint(x: r.minX, y: r.midY)); p.addLine(to: CGPoint(x: r.maxX, y: r.midY)); return p }
}

enum BuildPage: Equatable { case block, program, goals, guide, goal, skills(String) }

// MARK: - Block

/// The block week by week: a card a week with its sessions as tiles, this week open to what each
/// session is. A tap on another week opens it where it is.
struct BlockPageView: View {
    @Environment(AppModel.self) private var app
    let topInset: CGFloat
    @Environment(\.dynamicTypeSize) private var textSize
    /// The week open, by its place in the block; nil until one is tapped (this week), -1 with all closed.
    @State private var picked: Int? = MotionShots.screen == "blockweek" ? 0 : nil

    var body: some View {
        let theme = app.theme
        let b = app.model("blockpage") { BlockPage(day: $0.day, records: $0.records, content: $0.content) }
        let cards = b.cards, open = picked ?? cards.firstIndex(where: \.now) ?? -1
        BigPage(theme: theme, band: Tab.build.band, title: b.name, topInset: topInset, back: { app.buildPage = nil }, line: b.line) {
            VStack(alignment: .leading, spacing: 8) {
                ForEach(Array(cards.enumerated()), id: \.offset) { i, c in
                    Group {
                        if i == open, i < b.weeks.count { opened(i, c, b.weeks[i], theme) } else { closed(i, c, theme) }
                    }
                    .rise(min(i + 1, 4))
                }
                VStack(spacing: 0) {
                    ChevronRow(theme: theme, title: "All blocks", sub: "", subOpacity: 0) { app.pushTrack("blocks") }
                    Rule(theme: theme)
                }
                .padding(.top, 14)
            }
            .padding(.horizontal, gutter).padding(.top, 34)
        }
    }

    private func pick(_ i: Int) {
        Haptics.play(.tap)
        withAnimation(Motion.collapse.animation) { picked = i }
    }

    private func closed(_ i: Int, _ c: BlockPage.WeekCard, _ theme: Theme) -> some View {
        Button { pick(i) } label: {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(c.title + (c.now ? ", now" : "")).studio(16, 500)
                    Text(c.sub).studio(13, 500).foregroundStyle(theme.dim)
                }
                Spacer(minLength: 8)
                HStack(spacing: 3) {
                    ForEach(Array(c.marks.enumerated()), id: \.offset) { k, m in SessionTile(mark: m, place: k, theme: theme).frame(width: 17, height: 17) }
                }
            }
            .foregroundStyle(theme.ink)
            .padding(.horizontal, 18).padding(.vertical, 17)
            .modifier(TileGround(theme: theme))
            .contentShape(Rectangle())
        }
        .buttonStyle(.studio)
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel(c.spoken)
        .accessibilityHint("Shows its sessions")
    }

    /// A week open: its sessions by day, then the average score and how much of the plan happened.
    private func opened(_ i: Int, _ c: BlockPage.WeekCard, _ w: BlockPage.Week, _ theme: Theme) -> some View {
        let l = theme.lit, easy = w.easy, start = w.start, next = c.marks.contains(.next)
        let o = app.model("blockweek:\(i)") {
            BlockPage.WeekOpen(day: $0.day, records: $0.records, content: $0.content, start: start, week: i + 1, easy: easy, next: next)
        }
        return VStack(alignment: .leading, spacing: 0) {
            Button { pick(-1) } label: {
                HStack {
                    Text((c.title + (c.now ? " \u{00B7} now" : "")).uppercased()).studio(11, 500, tracking: 0.99)
                    Spacer(minLength: 8)
                    Text(c.count.uppercased()).studio(11, 500, tracking: 0.99)
                }
                .padding(.bottom, 14).contentShape(Rectangle())
            }
            .buttonStyle(.studio)
            .accessibilityElement(children: .ignore)
            .accessibilityAddTraits(.isButton)
            .accessibilityLabel(c.spoken)
            .accessibilityHint("Closes the week")
            ForEach(Array(o.rows.enumerated()), id: \.offset) { _, r in
                Rectangle().fill(l.words.opacity(0.22)).frame(height: 1)
                if let ts = r.timestamp {
                    Button { app.pushTrack("workout:\(r.date):\(ts)") } label: { row(r, l) }
                        .buttonStyle(.studio)
                        .accessibilityElement(children: .ignore).accessibilityAddTraits(.isButton)
                        .accessibilityLabel(r.spoken).accessibilityHint("Opens the session")
                } else {
                    row(r, l).accessibilityElement(children: .ignore).accessibilityLabel(r.spoken)
                }
            }
            if !o.foot.isEmpty {
                Rectangle().fill(l.words.opacity(0.22)).frame(height: 1)
                Text(o.foot).studio(13, 500).opacity(0.8).fixedSize(horizontal: false, vertical: true).padding(.top, 14).padding(.bottom, 4)
            }
        }
        .foregroundStyle(l.words)
        .padding(.horizontal, 18).padding(.top, 20).padding(.bottom, 14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(l.ground).aboveLines(corner: 22))
    }

    private func row(_ r: BlockPage.WeekOpen.Row, _ l: (ground: Color, words: Color, button: Color, onButton: Color)) -> some View {
        HStack(spacing: 10) {
            Text(r.day).studio(15, 500).opacity(0.7).lineLimit(1).fixedSize().frame(minWidth: textSize > .large ? 54 : 36, alignment: .leading)
            Text(r.name).studio(15, 500).multilineTextAlignment(.leading).opacity(r.end == .missed ? 0.7 : 1)
            Spacer(minLength: 8)
            if !r.right.isEmpty {
                Text(r.right.uppercased()).studio(11, 500, tracking: 0.99).foregroundStyle(r.end == .next ? l.button : l.words)
                    .opacity(r.end == .next ? 1 : 0.7).lineLimit(1).fixedSize()
            }
            if r.end == .done {
                TickMark().stroke(l.words, style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round)).frame(width: 13, height: 13)
            }
        }
        .padding(.vertical, 8).frame(minHeight: 44).contentShape(Rectangle())
    }
}

// MARK: - Weight

/// The weigh-in: the guidance lines and notes, the number, ± steps and Save. On Progress' Weight page.
struct WeighInForm: View {
    @Environment(AppModel.self) private var app
    @State private var kg = ""
    /// A weight far off the last one, asked about once: tapped again, it saves.
    @State private var asked: Double? = nil
    @FocusState private var typing: Bool
    /// After a save.
    var onSaved: () -> Void = {}

    var body: some View {
        let theme = app.theme
        let g = app.model("weighin") { inp in WeightGuidance(day: inp.day, records: inp.records, content: inp.content) }
        let v = Double(kg.replacingOccurrences(of: ",", with: "."))
        VStack(alignment: .leading, spacing: 0) {
            VStack(spacing: 6) {
                ForEach(g.lines.indices, id: \.self) { i in
                    HStack { Text(g.lines[i].0); Spacer(); Text(g.lines[i].1) }.studio13(theme)
                }
            }
            .padding(.top, 16)
            note(g.why, theme).padding(.top, 12)
            if let r = g.recent { note(r, theme).padding(.top, 8) }
            HStack(alignment: .lastTextBaseline, spacing: 6) {
                TextField("", text: $kg, prompt: Text("0.0").foregroundStyle(theme.ink.opacity(0.3)))
                    .font(Inter.font(46, 300)).foregroundStyle(theme.ink).multilineTextAlignment(.center)
                    .keyboardType(.decimalPad).focused($typing)
                    .frame(width: 130, height: 58)
                    .background(RoundedRectangle(cornerRadius: 12).fill(theme.mode == .white ? Color.white : theme.ink.opacity(0.08)))
                    .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(theme.ink.opacity(0.12), lineWidth: 1))
                Text(app.units.w).studio(15, 500).foregroundStyle(theme.ink).opacity(0.6)
            }
            .frame(maxWidth: .infinity).padding(.top, 24)
            HStack(spacing: 8) {
                ForEach([-0.5, -0.1, 0.1, 0.5], id: \.self) { d in
                    Button { step(d, from: v) } label: {
                        Text(stepText(d)).kicker().foregroundStyle(theme.ink)
                            .accessibilityLabel(stepVoice(d))
                            .frame(maxWidth: .infinity).frame(height: 44)
                            .overlay(Capsule().strokeBorder(theme.ink.opacity(0.34), lineWidth: 1))
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.studio)
                }
            }
            .padding(.top, 16)
            PillButton(title: saveTitle(v), theme: theme, size: .wide) { save(v, was: g.latest) }
                .padding(.top, 16)
        }
        .padding(.horizontal, gutter)
        .onAppear {
            if kg.isEmpty, let s = g.start { kg = s }
            // cutDueFor keeps this block's answer the first time it is known.
            if let w = g.phaseWrite { app.write([w]) }
        }
    }

    private func stepText(_ d: Double) -> String { (d > 0 ? "+" : "\u{2212}") + String(format: "%.1f", abs(d)) }
    private func stepVoice(_ d: Double) -> String { (d > 0 ? "Add " : "Take off ") + String(format: "%.1f", abs(d)) + " " + app.units.wSpoken }

    /// The field is in your unit (kg or lb); an empty one starts from 75 kg.
    private func step(_ d: Double, from v: Double?) {
        Haptics.play(.tick)
        let fallback = app.units.shownWeight(75)
        let base: Double = (v ?? 0) > 0 ? (v ?? fallback) : fallback
        kg = toFixed(JS.round((base + d) * 10) / 10, 1)
    }

    private func note(_ t: String, _ theme: Theme) -> some View {
        Text(t).studio(13, 500).foregroundStyle(theme.ink).lineSpacing(4).fixedSize(horizontal: false, vertical: true)
            .calloutRule(theme)
    }

    /// "Save 81.4 kg" (or lb), or "Log weight" before a number is in.
    private func saveTitle(_ v: Double?) -> String {
        guard let w = v, w > 0 else { return "Log weight" }
        return "Save " + toFixed(w, 1) + " " + app.units.w
    }

    /// What was typed, in your unit, saved as kg.
    private func save(_ v: Double?, was: Double?) {
        guard v.map({ $0 > 0 }) == true, let w = app.units.kg(fromInput: kg, was: was), w > 0 else { Haptics.play(.error); app.showToast("Enter a weight"); return }
        switch WeightGuidance.check(w, last: was, units: app.units) {
        case .refuse(let t): Haptics.play(.error); app.showToast(t); return
        case .sure(let t) where asked != w: asked = w; Haptics.play(.error); app.showToast(t, long: true); return
        default: break
        }
        typing = false; asked = nil
        let r = WeightGuidance.save(w, day: app.day, records: app.records)
        let before = app.records[r.key]
        app.write([r])
        app.showToast("Weight logged", undo: { [app] in app.write([(key: r.key, value: before)]) })
        onSaved()
    }
}

private extension View {
    func studio13(_ theme: Theme) -> some View { self.font(Inter.font(13, 500)).foregroundStyle(theme.ink) }
}

// MARK: - Plan the week

struct ProgramView: View {
    @Environment(AppModel.self) private var app
    @State private var p: ProgramSetup? = nil
    @State private var more = false
    /// "Some days at home" ticked (nil: as the saved setup has it), and the Sport row open.
    @State private var homeOpen: Bool? = nil
    @State private var sportOpen = false
    /// When and What, each open or shut. When starts open while no day is chosen.
    @State private var whenOpen = false
    @State private var whatOpen = false
    @State private var toastUndoes = false
    @State private var toastSerial = 0
    @State private var toast: String? = nil
    /// The last Rebalance / Top up / Clear, to put back (offerWeekUndo), and what it was.
    @State private var undo: (label: String, entries: [(key: String, value: JSONValue?)])? = nil
    /// Clear plan, asked first.
    @State private var confirmClear = false

    var body: some View {
        let theme = app.theme
        let setup = p ?? ProgramSetup(day: app.day, records: app.records, content: app.content)
        SheetPage(theme: theme, band: Tab.build.band, title: "Plan the week", back: { app.buildPage = nil },
                  scrollTo: app.programMore ? "more-end" : app.programSport ? "sport-end" : nil) {
            VStack(alignment: .leading, spacing: 0) {
                // Three rows, each one sentence that opens in place (2026-12-26): when, what, sport.
                Rule(theme: theme).padding(.top, 16)
                SummaryRow(theme: theme, label: "When", title: setup.whenTitle, sub: setup.whenSub, open: whenOpen) {
                    withAnimation(Motion.collapse.animation) { whenOpen.toggle() }
                }
                if whenOpen {
                    VStack(alignment: .leading, spacing: 0) {
                    Text("Which days can you train?").studio(13, 500).foregroundStyle(theme.ink).padding(.top, 2)
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(minimum: 60, maximum: 84), spacing: 0, alignment: .leading), count: 4), alignment: .leading, spacing: 24) {
                        ForEach(ProgramSetup.weekdays, id: \.self) { d in
                            Button { edit { s in if s.days.contains(d) { s.days.removeAll { $0 == d } } else { s.days = ProgramSetup.weekdays.filter { s.days.contains($0) || $0 == d } } } } label: {
                                HStack(spacing: 14) {
                                    TickCircle(on: setup.days.contains(d), theme: theme)
                                    Text(d.uppercased()).studio(11, 500, tracking: 1.32).lineLimit(1).minimumScaleFactor(0.8).foregroundStyle(theme.ink)
                                }
                                .padding(.vertical, 12).contentShape(Rectangle()).padding(.vertical, -12)
                            }
                            .buttonStyle(.studio)
                            .accessibilityLabel(d)
                            .accessibilityAddTraits(setup.days.contains(d) ? [.isSelected] : [])
                        }
                    }
                    .padding(.top, 30)
                    // One length for every day, or (ticked) a length for each day you train.
                    SessionLengthRows(setup: setup, theme: theme, edit: { f in edit(f) }) {
                        HStack(spacing: 18) {
                            Text("SESSION LENGTH").studio(11, 500, tracking: 1.1).foregroundStyle(theme.ink)
                            Menu {
                                ForEach(ProgramSetup.lengths, id: \.value) { l in Button(l.label) { edit { $0.sessionLength = l.value } } }
                            } label: {
                                selectBox(ProgramSetup.lengthLabel(setup.sessionLength), width: 180, theme)
                            }
                        }
                    }
                    .padding(.top, 36)
                    NoGymRow(setup: setup, theme: theme) { edit { $0.flags["bodyweightAll"] = !($0.flags["bodyweightAll"] ?? false) } }
                        .padding(.top, 16)
                    if setup.flags["bodyweightAll"] == true { BarTick(on: setup.bar, theme: theme) { edit { $0.bar.toggle() } }.padding(.top, 16).padding(.leading, 34) }
                    if setup.flags["bodyweightAll"] != true { HomeDayRows(setup: setup, theme: theme, open: Binding(get: { homeOpen ?? !setup.homeDays.isEmpty }, set: { homeOpen = $0 }), edit: { f in edit(f) })
                        .padding(.top, 16) }
                    }
                    .padding(.bottom, 24)
                }
                Rule(theme: theme)
                SummaryRow(theme: theme, label: "What", title: setup.whatTitle, sub: setup.whatSub, open: whatOpen) {
                    withAnimation(Motion.collapse.animation) { whatOpen.toggle() }
                }
                if whatOpen {
                    VStack(alignment: .leading, spacing: 0) {
                        // The planner's own counts until one is stepped; then that count is planned.
                        Rule(theme: theme)
                        CountRow(theme: theme, label: "Lifts a week", value: setup.planLifts, byHand: setup.lifts != nil, most: setup.days.count,
                                 step: { n in edit { $0.step(lifts: n) } }, auto: { edit { $0.lifts = nil } })
                        Rule(theme: theme)
                        CountRow(theme: theme, label: "Runs a week", value: setup.planRuns, byHand: setup.runs != nil, most: setup.days.count,
                                 step: { n in edit { $0.step(runs: n) } }, auto: { edit { $0.runs = nil } })
                    VStack(spacing: 0) {
                        pillRow("Goals", setup.goalsSummary, theme) { app.goalsFromProgram = true; app.buildPage = .goals }
                        Rule(theme: theme)
                    }
                        VStack(alignment: .leading, spacing: 16) {
                            ForEach(ProgramSetup.options.filter { $0.key != "bodyweightAll" }, id: \.key) { o in
                                Button { edit { $0.flags[o.key] = !($0.flags[o.key] ?? o.def) } } label: {
                                    HStack(spacing: 14) {
                                        TickCircle(on: setup.flags[o.key] ?? o.def, theme: theme)
                                        Text(o.label).studio(13, 500).foregroundStyle(theme.ink)
                                        Spacer(minLength: 0)
                                    }
                                    .frame(minHeight: 28).tapArea(8)
                                }
                                .buttonStyle(.studio)
                                .accessibilityAddTraits(setup.flags[o.key] ?? o.def ? [.isSelected] : [])
                            }
                        }
                        .padding(.top, 20)
                    // One More: two a day, the split, deload and Weeks, then Rebalance and Top up.
                    DisclosureRow(theme: theme, title: "More", open: more) { withAnimation(Motion.collapse.animation) { more.toggle() } }
                        .padding(.top, 8)
                    if more {
                        // Two a day, the split and the deload box sit here since 2026-12-21: the
                        // planner's own choice is right for most weeks.
                        Button { edit { $0.multiSessionOk.toggle() } } label: {
                            HStack(spacing: 14) {
                                TickCircle(on: setup.multiSessionOk, theme: theme)
                                Text("Two sessions on one day is fine").studio(13, 500).foregroundStyle(theme.ink)
                                Spacer(minLength: 0)
                            }
                            .frame(minHeight: 28).tapArea(8)
                        }
                        .buttonStyle(.studio)
                        .accessibilityLabel("Two sessions on one day is fine")
                        .accessibilityAddTraits(setup.multiSessionOk ? [.isSelected] : [])
                        .padding(.top, 16)
                        VStack(spacing: 0) {
                            Rule(theme: theme)
                            HStack {
                                Text("SPLIT").kicker().frame(width: 98, alignment: .leading)
                                Menu {
                                    Button(setup.recommended.isEmpty ? "Auto" : "\(setup.recommended) (auto)") { edit { $0.split = "auto" } }
                                    ForEach(ProgramSetup.splits, id: \.value) { s in Button(s.label) { edit { $0.split = s.value } } }
                                } label: { selectBox(setup.splitLabel, width: 164, theme) }
                                Spacer()
                            }
                            .foregroundStyle(theme.ink).frame(height: 43)
                            Rule(theme: theme)
                            Button { edit { $0.deload.toggle() } } label: {
                                HStack {
                                    Text("EASY WEEK").kicker().frame(width: 98, alignment: .leading)
                                    Text("~50% VOLUME").studio(11.5, 500)
                                    Spacer()
                                    TickCircle(on: setup.deload, theme: theme).padding(.trailing, 10)
                                }
                                .foregroundStyle(theme.ink).frame(height: 44).contentShape(Rectangle())
                            }
                            .buttonStyle(.studio)
                            .accessibilityLabel("Easy week, about half the sets")
                            .accessibilityAddTraits(setup.deload ? [.isSelected] : [])
                        }
                        .padding(.top, 22)
                    }
                    if more {
                        weeksAndDaysOff(setup, theme).padding(.top, 28)
                        moreActions(theme).padding(.top, 10).id("more-end")
                    }
                    }
                    .padding(.bottom, 24)
                }
                Rule(theme: theme)
                // The sport: its row says what is set, and opens in place to change it.
                let sport = SportSetup(day: app.day, records: app.records, content: app.content)
                let sportWords = sport.summary.components(separatedBy: " \u{00B7} ")
                let sportDays = sportWords.dropFirst().joined(separator: " \u{00B7} "), sportSub = sportDays.prefix(1).uppercased() + sportDays.dropFirst()
                SummaryRow(theme: theme, label: "Sport", title: sport.key == nil ? "None" : sportWords[0],
                           sub: sport.key == nil ? "Add one if you play" : sportSub, open: sportOpen) {
                    withAnimation(Motion.collapse.animation) { sportOpen.toggle() }
                }
                if sportOpen {
                    SportRows(sport: sport, theme: theme) { f in
                        var s = sport; f(&s)
                        let w = s.saveWrites(app.records)
                        if !w.isEmpty { undo = nil; app.write(w) }
                    }
                    .padding(.bottom, 20).id("sport-end")
                }
                Rule(theme: theme)
                PillButton(title: "Generate", theme: theme, size: .wide) { generate(setup) }
                    .padding(.top, 35)
                // Clear plan sits under Generate (back here 2026-12-26: it was hard to find in Settings).
                if ProgramMore.hasPlan(day: app.day, records: app.records) {
                    Button { confirmClear = true } label: {
                        Text("Clear plan").studio(14, 500).underline().foregroundStyle(theme.ink)
                            .frame(maxWidth: .infinity, minHeight: 48).contentShape(Rectangle())
                    }
                    .buttonStyle(.studio).padding(.top, 6)
                }
                weekList(theme).padding(.top, 34)
            }
            .padding(.horizontal, gutter)
        }
        .overlay(alignment: .bottom) {
            if let t = toast {
                ToastPill(text: t, theme: theme) {
                    if toastUndoes, undo != nil {
                        Button { restore() } label: { Text("Undo").studio(13, 500).underline().foregroundStyle(theme.paper).padding(14).contentShape(Rectangle()).padding(-14) }
                            .buttonStyle(.studio)
                    }
                }
                .id(t).padding(.bottom, 90)
            }
        }
        .confirmationDialog("Clear the whole plan?", isPresented: $confirmClear, titleVisibility: .visible) {
            Button("Clear plan", role: .destructive) {
                run(ProgramMore.clearAll(day: app.day, records: app.records, content: app.content), "clear")
            }
        } message: { Text("Every session from today on goes, except a coach\u{2019}s. You can undo it straight after.") }
        // Generate on a week already planned: the replan is read first, then taken or left.
        .replanCover(app, host: .program)
        // Leaving with an Undo still offered: it goes with you, in the app's toast.
        .onDisappear { handUndo() }
        .onAppear {
            if p == nil {
                var s = ProgramSetup(day: app.day, records: app.records, content: app.content)
                // The split was kept on the phone only until 2026-12-22; it moves into the setup with the next change.
                if app.records.object("settings:trainingSetup")?["split"] == nil, let sp = UserDefaults.standard.string(forKey: "program:split") { s.split = sp }
                let wk: Int = UserDefaults.standard.integer(forKey: "program:weeks")
                if wk > 0 { s.weeks = wk }
                p = s
            }
            if app.programMore { more = true; whatOpen = true }
            if app.programSport { sportOpen = true }
            if app.programWhen || (p?.days.isEmpty ?? false) { whenOpen = true }
            if app.programWhat { whatOpen = true }
        }
    }

    /// More's Weeks select (1, 4 or 8 weeks), and this week's days already marked off (dayoff:<date>)
    /// with a × to clear. Marking a day off lives in Day options.
    private func weeksAndDaysOff(_ setup: ProgramSetup, _ theme: Theme) -> some View {
        let off = ProgramMore.unavailable(day: app.day, records: app.records)
        return VStack(alignment: .leading, spacing: 0) {
            Rule(theme: theme)
            HStack(spacing: 0) {
                Text("WEEKS").kicker().frame(width: 98, alignment: .leading)
                Menu {
                    ForEach(ProgramMore.weekChoices, id: \.value) { c in Button(c.label) { Haptics.play(.tick); edit { $0.weeks = c.value } } }
                } label: {
                    selectBox(ProgramMore.weekChoices.first { $0.value == setup.weeks }?.label ?? "\(setup.weeks) weeks", width: 97, theme)
                }
                .accessibilityLabel("How many weeks to generate")
                Spacer()
            }
            .foregroundStyle(theme.ink).frame(height: 45)
            Rule(theme: theme)
            // Days already marked off, each with a × to clear (skipping a day lives in Day options).
            if !off.isEmpty {
                HStack(spacing: 6) {
                    Text("Unavailable:").studio(13, 500)
                    ForEach(off, id: \.self) { d in
                        Button {
                            let was = app.records["dayoff:\(d)"]
                            app.write([("dayoff:\(d)", nil)])
                            undo = ("day off", [("dayoff:\(d)", was)])
                            show("\(ProgramMore.dateWords(d, today: app.day.today)) can be trained again", undoes: true)
                        } label: {
                            Text("\(ProgramMore.dateWords(d, today: app.day.today)) \u{00D7}").studio(13, 500)
                                .padding(.horizontal, 10).frame(height: 28).overlay(Capsule().strokeBorder(theme.ink.opacity(0.35), lineWidth: 1))
                                .padding(.vertical, 8).contentShape(Rectangle()).padding(.vertical, -8)
                        }
                        .buttonStyle(.studio)
                        .accessibilityLabel("\(ProgramMore.dateWords(d, today: app.day.today)) is unavailable. Tap to clear")
                    }
                }
                .foregroundStyle(theme.ink).padding(.top, 8)
            }
        }
    }

    /// More's buttons: Rebalance week and Top up (Clear plan is under Generate, and in Settings; Export calendar and Plan check are
    /// cut, CUTS 12 and 13), and Undo for the last of them.
    private func moreActions(_ theme: Theme) -> some View {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                // Each has Undo below, so one tap does it.
                outline("Rebalance week", theme) {
                    run(ProgramMore.rebalance(day: app.day, records: app.records, content: app.content), "rebalance")
                }
                outline(ProgramMore.topUpLabel(app.records), theme) {
                    run(ProgramMore.topUp(day: app.day, records: app.records, content: app.content), "top up")
                }
            }
            if let u = undo {
                outline("Undo \(u.label)", theme) {
                    restore()
                }
            }
        }
    }

    /// The page closing with an Undo pending: the app's toast offers it for its few seconds.
    private func handUndo() {
        guard let u = undo else { return }
        undo = nil
        let entries = u.entries
        app.showToast(u.label == "clear" ? "Plan cleared" : "Plan changed (\(u.label))", undo: { [app] in
            app.write(entries)
            app.showToast("Plan restored")
        })
    }

    private func run(_ o: ProgramMore.Outcome, _ label: String) {
        if !o.writes.isEmpty { app.write(o.writes); undo = (label, o.undo); refreshDeload() }
        show(o.message, undoes: !o.writes.isEmpty)
    }

    private func outline(_ title: String, _ theme: Theme, tint: Color? = nil, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title.uppercased()).kicker().multilineTextAlignment(.center).foregroundStyle(tint ?? theme.ink)
                .padding(.horizontal, 12).frame(maxWidth: .infinity).frame(minHeight: 48)
                .overlay(Capsule().strokeBorder(tint ?? theme.ink.opacity(0.35), lineWidth: 1))
                .contentShape(Capsule())
        }
        .buttonStyle(.studio)
    }

    /// Every change saves at once (the setup record and the deload box); the split and the weeks
    /// to generate stay on the phone. Back loses nothing.
    private func edit(_ f: (inout ProgramSetup) -> Void) {
        var s = p ?? ProgramSetup(day: app.day, records: app.records, content: app.content)
        // The box as the records have it, so only a tap on it changes the week.
        s.deload = ProgramSetup.deload(app.records, today: app.day.today)
        f(&s); p = s
        let w = s.saveWrites(day: app.day, records: app.records, content: app.content)
        // An Undo from before this change would write the plan it was made from.
        if !w.isEmpty {
            undo = nil; app.write(w)
            // The counts and the words on the rows, as the saved setup now plans.
            s.refresh(day: app.day, records: app.records, content: app.content); p = s
        }
        UserDefaults.standard.set(s.weeks, forKey: "program:weeks")
    }

    private func generate(_ s: ProgramSetup) {
        let g = s.generate(day: app.day, records: app.records, content: app.content)
        // Full, or planned on days you no longer train: planned again, not added to.
        if g.full || s.oldDays(day: app.day, records: app.records) { previewReplan(s, else: g); return }
        put(g, "generate")
    }

    /// Every day is planned already: the days ahead planned again, shown before anything is saved.
    private func previewReplan(_ s: ProgramSetup, else g: ProgramSetup.Generated) {
        let r = s.replan(day: app.day, records: app.records, content: app.content)
        if r.failed || r.writes.isEmpty { if g.full { show(r.message) } else { put(g, "generate") }; return }
        if !app.offerReplan(r.writes, host: .program, use: { put(r, "replan") }) {
            if g.full { show("Your days are already planned, and a replan would not change them.") } else { put(g, "generate") }
        }
    }

    /// A day held: locked, or unlocked if it was.
    private func lock(_ date: String) {
        let o = PlanLock.toggle(date, day: app.day, records: app.records)
        if o.refused { Haptics.play(.error) } else {
            Haptics.play(.success)
            // An Undo from before the lock would write the day without it.
            undo = nil
            app.write(o.writes)
        }
        show(o.message)
    }

    /// Generate's or a replan's writes, with Undo.
    private func put(_ g: ProgramSetup.Generated, _ label: String) {
        if !g.writes.isEmpty {
            let before: [(key: String, value: JSONValue?)] = g.writes.map { (key: $0.key, value: app.records[$0.key]) }
            app.write(g.writes)
            undo = g.placed > 0 ? (label, before) : nil
            refreshDeload()
        }
        show(g.message, undoes: !g.writes.isEmpty)
    }

    private func refreshDeload() { p?.deload = ProgramSetup.deload(app.records, today: app.day.today) }

    /// `undoes`: the change just made can be put back from the message itself.
    private func show(_ t: String, undoes: Bool = false) {
        toast = t; toastUndoes = undoes && undo != nil
        toastSerial += 1
        let mine = toastSerial, ms = AppModel.toastMs(undo: toastUndoes, long: false)
        Task { try? await Task.sleep(nanoseconds: UInt64(ms * 1_000_000)); if toastSerial == mine { toast = nil } }
    }
    private func restore() {
        guard let u = undo else { return }
        app.write(u.entries); undo = nil; refreshDeload(); show("Plan restored")
    }

    /// The week as planned, Monday to Sunday.
    private func weekList(_ theme: Theme) -> some View {
        let w = PlannedWeek(day: app.day, records: app.records)
        return VStack(spacing: 0) {
            HStack {
                Text("THIS WEEK").studio(11, 500, tracking: 1.32)
                Spacer()
            }
            .foregroundStyle(theme.ink).padding(.bottom, 10)
            ForEach(w.days, id: \.date) { d in
                VStack(spacing: 0) {
                    Rule(theme: theme)
                    HStack(alignment: .firstTextBaseline) {
                        Text(d.name.uppercased()).studio(11, 500, tracking: 1.32).frame(width: 52, alignment: .leading)
                            .opacity(d.today ? 1 : 0.7)
                        Text(d.words).studio(14, 500).opacity(d.sessions.isEmpty ? 0.5 : 1)
                        Spacer()
                        if d.locked { LockedTag(theme: theme) }
                        RowChevron(theme: theme)
                    }
                    .foregroundStyle(theme.ink).frame(minHeight: 44).contentShape(Rectangle())
                    .onTapGesture { openDay(d.date) }
                    // Held: the day is locked (a replan, Rebalance and Clear leave it), or unlocked.
                    .onLongPressGesture(minimumDuration: 0.45) { lock(d.date) }
                    .accessibilityElement(children: .combine)
                    .accessibilityAddTraits(.isButton)
                    .accessibilityHint("Day options")
                    .accessibilityAction(named: Text(verbatim: d.locked ? "Unlock" : "Lock")) { lock(d.date) }
                }
            }
            Rule(theme: theme)
            Text(PlanLock.hint).studio(13, 500).foregroundStyle(theme.ink.opacity(0.75))
                .fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading).padding(.top, 12)
        }
    }

    private func selectBox(_ text: String, width: CGFloat, _ theme: Theme) -> some View {
        VStack(spacing: 0) {
            HStack {
                Text(text).studio(16, 400).foregroundStyle(theme.ink)
                Spacer()
                Image(systemName: "chevron.down").font(.system(size: 11, weight: .bold)).foregroundStyle(theme.ink).accessibilityHidden(true)
            }
            .padding(.horizontal, 12).frame(height: 40)
            Rectangle().fill(theme.ink.opacity(0.45)).frame(height: 1)
        }
        .frame(width: width).contentShape(Rectangle())
    }

    private func pillRow(_ title: String, _ value: String, _ theme: Theme, action: @escaping () -> Void) -> some View {
        ChevronRow(theme: theme, title: title, sub: value, action: action)
    }

    /// A day of the week: Program (a full-screen cover) goes down, then the day's options come up.
    private func openDay(_ date: String) {
        app.buildPage = nil
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 350_000_000)
            app.trainSheet = .dayOptions(date)
        }
    }

    /// A row that only says something (no chevron, not a button): ChevronRow's words and height.
    private func plainRow(_ title: String, _ value: String, _ theme: Theme) -> some View {
        VStack(spacing: 0) {
            Rule(theme: theme)
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title.uppercased()).studio(11, 500, tracking: 1.0)
                    if !value.isEmpty { Text(value).studio(12, 400).lineLimit(1).minimumScaleFactor(0.8) }
                }
                Spacer(minLength: 0)
            }
            .foregroundStyle(theme.ink)
            .lineBox(54)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(voice(title, value))
    }
}

// MARK: - Goals

struct GoalsView: View {
    @Environment(AppModel.self) private var app
    @State private var goals: [Goals.Goal]? = nil
    @State private var editing: UUID? = nil
    /// Goals added here and not touched yet: Back leaves them out. `chose`: a kind was picked.
    @State private var untouched: Set<UUID> = []
    @State private var chose = false
    /// Step one of a goal: what you want. Step two is its numbers.
    @State private var picking = false
    /// What is typed in a field, as typed, until the goal is left (the number is kept as well).
    @State private var drafts: [String: String] = [:]
    /// The running starting point's answers, saved with the goals (nil: as saved).
    @State private var runFar: Double?? = nil
    @State private var runOften: Double?? = nil

    var body: some View {
        let theme = app.theme
        let list = goals ?? Goals.board(day: app.day, records: app.records)
        SheetPage(theme: theme, band: Tab.build.band, title: "Goals", back: { back() }, scrollTo: Self.shotScroll) {
            VStack(alignment: .leading, spacing: 10) {
                // Two panes, one sheet (the old app's goal list and goal editor): opening a lane
                // swaps the list for that goal's own fields and an "All goals" back control.
                if let id = editing, let g = list.first(where: { $0.id == id }) {
                    if picking { wantStep(g, list, theme).transition(.opacity) } else { editor(g, list, theme).transition(.opacity) }
                } else {
                    Text("Up to 3. The main one shapes your week.").studio(13.5, 500).foregroundStyle(theme.ink).padding(.top, 2)
                    VStack(spacing: 0) {
                        ForEach(Goals.sorted(list)) { g in
                            ChevronRow(theme: theme, title: goalTitle(g), sub: app.units.text(g.lane)) { open(g.id) }
                                .accessibilityLabel(goalVoice(g))
                        }
                        Rule(theme: theme)
                    }
                    .padding(.top, 10)
                    if list.count < 3 {
                        Button {
                            let l = Goals.adding(list); goals = l; if let last = l.last { untouched.insert(last.id); open(last.id); picking = true }
                        } label: {
                            Text("+ add goal").studio(12, 500).foregroundStyle(theme.ink).frame(maxWidth: .infinity).lineBox(48)
                                .overlay(Capsule().strokeBorder(theme.ink.opacity(0.45), style: StrokeStyle(lineWidth: 1, dash: [3, 3])))
                        }
                        .buttonStyle(.studio).padding(.top, 8)
                    }
                }
                if !(picking && editing != nil) {
                    PillButton(title: "Save goals", theme: theme, size: .wide) {
                        if saveAll(list, goalsToo: true) { leave() }
                    }
                    .padding(.top, editing == nil ? 14 : 40)
                }
            }
            .padding(.horizontal, gutter).padding(.top, 12)
            .animation(Motion.sectionSlide.animation, value: editing)
            .animation(Motion.sectionSlide.animation, value: picking)
        }
        .replanCover(app, host: .goals)
        .onAppear {
            // Plan's Change goal: straight to the main goal, at what you want.
            guard app.goalChange, editing == nil else { return }
            app.goalChange = false
            var l = Goals.board(day: app.day, records: app.records)
            if l.isEmpty { l = Goals.adding(l) }
            goals = l; editing = Goals.sorted(l).first?.id; picking = true
        }
        #if DEBUG
        .onAppear {
            // -PMScreen goaledit: the main goal open in the editor.
            if UserDefaults.standard.string(forKey: "PMScreen") == "goaledit", editing == nil {
                let l = Goals.board(day: app.day, records: app.records); goals = l; editing = l.first?.id
            }
            // -PMScreen runstart: the running goal open, scrolled to its starting point.
            if UserDefaults.standard.string(forKey: "PMScreen") == "runstart", editing == nil {
                let l = Goals.board(day: app.day, records: app.records); goals = l; editing = l.first { $0.type == "running" }?.id
            }
        }
        #endif
    }

    private func open(_ id: UUID?) { editing = id; drafts = [:]; picking = false }

    /// Step one: what you want, as four plain choices. Picking one moves on to its numbers.
    private func wantStep(_ g: Goals.Goal, _ list: [Goals.Goal], _ theme: Theme) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("What do you want?").studio(30, 400, tracking: -0.6).foregroundStyle(theme.ink).padding(.top, 18).padding(.bottom, 6)
                .accessibilityAddTraits(.isHeader)
            ForEach(Goals.wants, id: \.key) { w in
                let on = w.key == g.type
                Button {
                    Haptics.play(.tick)
                    untouched.remove(g.id); chose = true
                    if !on { drafts = [:]; update(g.id, list) { $0.changeType(w.key) } }
                    withAnimation(Motion.sectionSlide.animation) { picking = false }
                } label: {
                    VStack(alignment: .leading, spacing: 5) {
                        Text(w.title).studio(21, 400, tracking: -0.3)
                        Text(w.line).studio(13, 500).opacity(0.75)
                    }
                    .foregroundStyle(on ? theme.lit.words : theme.ink)
                    .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 20).padding(.vertical, 18)
                    .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(on ? theme.lit.ground : theme.paper))
                }
                .buttonStyle(.studio)
                .accessibilityLabel(w.title + ". " + w.line).accessibilityAddTraits(on ? .isSelected : [])
            }
        }
    }

    /// The header's back: from a goal's form to the list, from the list off the page, saving what
    /// changed first (a refused save says why and stays).
    private func back() {
        if editing != nil { withAnimation(Motion.sectionSlide.animation) { open(nil) }; return }
        let list = goals ?? Goals.board(day: app.day, records: app.records)
        // Half an answer about your running cannot be kept: Back leaves without it.
        let saved = RunStart.picked(app.records)
        let far: Double? = runFar ?? saved.far, often: Double? = runOften ?? saved.often
        if (far == nil) != (often == nil) { runFar = nil; runOften = nil }
        // Only looked at, or a goal added and left as it was: nothing to save.
        let kept = untouched.isEmpty ? list : Goals.normalised(list.filter { !untouched.contains($0.id) })
        let changed = goals != nil && !kept.isEmpty && (chose || !Goals.same(kept, Goals.board(day: app.day, records: app.records)))
        if saveAll(kept.isEmpty ? list : kept, goalsToo: changed) { leave() }
    }

    /// Back to Program when it was opened from there, else to Plan.
    private func leave() {
        let back = app.goalsFromProgram
        app.goalsFromProgram = false
        app.buildPage = nil
        guard back else { return }
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(420))
            if app.buildPage == nil, app.tab == .build { app.buildPage = .program }
        }
    }

    /// A race time typed that is not one (or not one anybody runs that far in).
    private func badTime(_ g: Goals.Goal) -> Bool {
        guard g.type == "running", let t = drafts["\(g.id)time"], !t.trimmingCharacters(in: .whitespaces).isEmpty else { return false }
        return Goals.raceTime(t, km: g.targetDistance) == nil
    }

    /// saveGoalsFromForm, with the running starting point when it was changed: the starting point
    /// first, then the goals with the skill goals standing today, first targets for goals without
    /// one, timelines, and the days ahead planned again. False when either is refused.
    private func saveAll(_ list: [Goals.Goal], goalsToo: Bool) -> Bool {
        if let bad = list.first(where: { badTime($0) }) {
            if editing != bad.id { editing = bad.id }
            Haptics.play(.error); app.showToast("That race time does not read as a time"); return false
        }
        var replanRuns = false
        if runFar != nil || runOften != nil {
            let saved = RunStart.picked(app.records)
            let far: Double? = runFar ?? saved.far
            let often: Double? = runOften ?? saved.often
            let rs = RunStart.save(far: far, often: often, today: app.day.today)
            if rs.writes.isEmpty { Haptics.play(.error); app.showToast(rs.result); return false }
            app.write(rs.writes)
            runFar = nil; runOften = nil
            replanRuns = true
        }
        if goalsToo {
            let r = GoalSave.save(list, day: app.day, records: app.records, content: app.content)
            if r.refused { Haptics.play(.error); app.showToast(r.toasts.first ?? ""); return false }
            // Goals that ask for another week: the replan is read here first, and the page leaves
            // once it is taken or left.
            let offered = app.saveGoals(r, host: .goals, after: { leave() })
            goals = nil
            if offered { return false }
        }
        // A new starting point plans the days ahead again, as new goals do.
        if replanRuns, list.contains(where: { $0.type == "running" }) {
            let rb = GoalSave.rebuild(app.records, day: app.day, content: app.content)
            if rb.generated {
                if app.offerReplan(rb.writes, host: .goals, after: { leave() }) {
                    app.showToast("Running starting point saved")
                    return false
                }
            }
        }
        if replanRuns, !goalsToo { app.showToast("Running starting point saved") }
        return true
    }

    /// A goal's row: "Main · Strength".
    private func goalTitle(_ g: Goals.Goal) -> String { g.roleLabel + " \u{00B7} " + Goals.short(g.type) }

    /// VoiceOver for a goal's row: the type, its role, its target.
    private func goalVoice(_ g: Goals.Goal) -> String {
        let type = Goals.types.first { $0.key == g.type }?.label ?? g.type
        let lane = g.lane.isEmpty ? "no target set" : app.units.text(g.lane)
        return type + ", " + g.roleLabel.lowercased() + ", " + lane
    }

    /// -PMScreen runstart scrolls to the starting point's save button.
    private static var shotScroll: String? {
        #if DEBUG
        if UserDefaults.standard.string(forKey: "PMScreen") == "runstart" { return "runstart-end" }
        #endif
        return nil
    }
    private func draft(_ g: Goals.Goal, _ k: String, _ shown: String) -> String { drafts["\(g.id)\(k)"] ?? shown }

    private func update(_ id: UUID, _ list: [Goals.Goal], _ f: (inout Goals.Goal) -> Void) {
        var l = list
        untouched.remove(id)
        if let i = l.firstIndex(where: { $0.id == id }) { f(&l[i]) }
        goals = l
    }

    /// One goal's form: Type, then what that type asks (power for strength; distance, time and
    /// race day for running), how much it matters, and Remove.
    private func editor(_ g: Goals.Goal, _ list: [Goals.Goal], _ theme: Theme) -> some View {
        let fields = Goals.fields(g.type)
        return VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 0) {
                    Text("Type").studio(11.5, 500).frame(width: 122, alignment: .leading)
                    Button { Haptics.play(.tap); withAnimation(Motion.sectionSlide.animation) { picking = true } } label: {
                        HStack {
                            Text(Goals.wants.first { $0.key == g.type }?.title ?? Goals.short(g.type)).studio(16, 500).lineLimit(1).minimumScaleFactor(0.7)
                            Spacer(minLength: 4)
                            Text("Change").studio(12, 500).underline()
                        }
                        .foregroundStyle(theme.ink).padding(.horizontal, 14).frame(height: 36)
                        .background(RoundedRectangle(cornerRadius: 14).fill(theme.paper))
                        .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(theme.line, lineWidth: 1))
                    }
                    .buttonStyle(.studio)
                    .accessibilityLabel("Type, " + (Goals.wants.first { $0.key == g.type }?.title ?? g.type)).accessibilityHint("Changes what you want")
                }
                .padding(.top, 30)
                if fields.contains("lift") {
                    HStack(spacing: 0) {
                        Text("Lift").studio(11.5, 500).frame(width: 122, alignment: .leading)
                        Menu {
                            Button("Pick one for me") { drafts = [:]; update(g.id, list) { $0.targetExercise = ""; $0.targetWeight = nil } }
                            ForEach(Goals.lifts(g.targetExercise), id: \.self) { l in
                                Button(l) { if l != g.targetExercise { drafts = [:]; update(g.id, list) { $0.targetExercise = l; $0.targetWeight = nil } } }
                            }
                            // Power work for this lift: a choice about the lift, so it lives with it.
                            if fields.contains("power") {
                                Divider()
                                Toggle("Train it explosively", isOn: Binding(get: { g.power }, set: { v in update(g.id, list) { $0.power = v } }))
                            }
                        } label: {
                            HStack {
                                Text(g.targetExercise.isEmpty ? "Pick one for me" : g.targetExercise).studio(16, 400).lineLimit(1).minimumScaleFactor(0.7)
                                Spacer(minLength: 4)
                                Image(systemName: "chevron.down").font(.system(size: 11, weight: .bold)).accessibilityHidden(true)
                            }
                            .foregroundStyle(theme.ink).frame(height: 44).contentShape(Rectangle())
                            .overlay(alignment: .bottom) { Rectangle().fill(theme.ink.opacity(0.3)).frame(height: 1) }
                        }
                        .accessibilityLabel("Lift")
                    }
                    .padding(.top, 14)
                    if fields.contains("power"), g.power {
                        Text("Trained explosively: sessions start with power work.").studio(12.5, 500).foregroundStyle(theme.dim).padding(.leading, 122).padding(.top, 6)
                    }
                    if !g.targetExercise.isEmpty {
                        let u = app.units
                        textRow(u.lb ? "Target weight (lb)" : "Target weight (kg)", "or leave blank", draft(g, "kg", g.targetWeight.map { JS.str(JS.round(u.shownWeight($0) * 10) / 10) } ?? ""), decimal: true) { v in
                            drafts["\(g.id)kg"] = v; update(g.id, list) { $0.targetWeight = u.kg(fromInput: v, was: nil).flatMap { (1...600).contains($0) ? $0 : nil } }
                        }
                        .padding(.top, 6)
                    }
                }
                if fields.contains("distance") {
                    // Typed in your unit (km or miles), kept in km.
                    let u = app.units
                    textRow(u.text("Target distance (km)"), "or leave blank", draft(g, "km", g.targetDistance.map { u.mi ? u.distanceNumber($0) : JS.str($0) } ?? ""), decimal: true) { v in
                        drafts["\(g.id)km"] = v; update(g.id, list) { $0.targetDistance = u.mi ? u.km(fromInput: v) : Double(v.replacingOccurrences(of: ",", with: ".")) }
                    }
                    .padding(.top, 14)
                }
                if fields.contains("time") {
                    textRow("Target time", "h:mm:ss", draft(g, "time", g.targetTime.map(Goals.timeText) ?? "")) { v in
                        drafts["\(g.id)time"] = v; update(g.id, list) { $0.targetTime = Goals.raceTime(v, km: $0.targetDistance) }
                    }
                    .padding(.top, 6)
                    if badTime(g) {
                        Text("Type it as 25:20, or 1:45:30").studio(12, 500).foregroundStyle(theme.bad).padding(.leading, 122).padding(.top, 5)
                    }
                }
                if fields.contains("date") {
                    // A date picker, so the day can't be typed wrong (stored as yyyy-mm-dd, as before).
                    dateRow("Race day", g.targetDate) { v in update(g.id, list) { $0.targetDate = v } }
                        .padding(.top, 6)
                }
                Text("How much does this one matter?").studio(20, 300).foregroundStyle(theme.ink).padding(.top, 32)
                VStack(spacing: 8) {
                    ForEach(Goals.formRoles, id: \.key) { r in
                        let on = g.role == r.key
                        Button { goals = Goals.setRole(list, g.id, r.key) } label: {
                            Text(r.ask.uppercased()).studio(12, 500, tracking: 1.6).multilineTextAlignment(.center)
                                .foregroundStyle(on ? theme.paper : theme.ink).padding(.horizontal, 20)
                                .frame(maxWidth: .infinity).frame(minHeight: 48)
                                .background(Capsule().fill(on ? theme.ink : .clear))
                                .overlay(Capsule().strokeBorder(theme.ink.opacity(on ? 0 : 0.35), lineWidth: 1))
                                .contentShape(Capsule())
                        }
                        .buttonStyle(.studioTick)
                        .accessibilityAddTraits(on ? .isSelected : [])
                    }
                }
                .padding(.top, 14)
                if list.count > 1 {
                    // One tap, with Undo (Back saves the list as it stands).
                    OutlinePill(title: "Remove this goal", theme: theme, tint: theme.bad) {
                        let before = list
                        goals = Goals.removing(list, g.id); open(nil)
                        app.showToast("Goal removed", undo: { goals = before })
                    }
                    .padding(.top, 25)
                }
            }
            // The running starting point shows only while the goal open here is the running one.
            if g.type == "running" { RunStartPanel(far: $runFar, often: $runOften).padding(.top, 34) }
        }
    }

    private static func ymdFormatter() -> DateFormatter {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX"); f.calendar = Calendar(identifier: .gregorian)
        f.timeZone = .current; f.dateFormat = "yyyy-MM-dd"
        return f
    }
    /// Race day: Pick a date (eight weeks out to start), then the system's date picker and Clear.
    private func dateRow(_ label: String, _ ymd: String?, _ set: @escaping (String?) -> Void) -> some View {
        let f = Self.ymdFormatter()
        let picked: Date? = ymd.flatMap { f.date(from: $0) }
        return HStack(spacing: 0) {
            Text(label).studio(11.5, 500).frame(width: 122, alignment: .leading)
            if let d = picked {
                DatePicker("", selection: Binding(get: { d }, set: { set(f.string(from: $0)) }), in: min(d, Date())..., displayedComponents: .date)
                    .labelsHidden().tint(app.theme.ink)
                Spacer(minLength: 8)
                Button { set(nil) } label: { LinkLabel("Clear").foregroundStyle(app.theme.ink) }
                    .buttonStyle(.studio)
            } else {
                Button { set(f.string(from: Date().addingTimeInterval(56 * 86_400))) } label: {
                    LinkLabel("Pick a date").foregroundStyle(app.theme.ink)
                }
                .buttonStyle(.studio)
                Spacer(minLength: 0)
            }
        }
        .frame(minHeight: 39)
        .foregroundStyle(app.theme.ink)
    }

    private func textRow(_ label: String, _ placeholder: String, _ v: String, decimal: Bool = false, _ set: @escaping (String) -> Void) -> some View {
        HStack(spacing: 0) {
            Text(label).studio(11.5, 500).frame(width: 122, alignment: .leading)
            VStack(spacing: 0) {
                TextField(placeholder, text: Binding(get: { v }, set: set)).font(Inter.font(16, 400)).frame(height: 38)
                    .keyboardType(decimal ? .decimalPad : .numbersAndPunctuation)
                Rectangle().fill(app.theme.ink.opacity(0.3)).frame(height: 1)
            }
        }
        .foregroundStyle(app.theme.ink)
    }
}

/// The Goal editor's "Running starting point" (the old app's #runStartPanel): two asked questions
/// as stacked pills; Save goals (or Back) saves them with the goals.
struct RunStartPanel: View {
    @Environment(AppModel.self) private var app
    @Binding var far: Double??
    @Binding var often: Double??

    var body: some View {
        let theme = app.theme
        let saved = RunStart.picked(app.records)
        let f = far ?? saved.far, o = often ?? saved.often
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 6) {
                Text("Running starting point".uppercased()).studio(11, 500, tracking: 0.99)
                Text("So the plan starts where you are, not where a beginner is.").studio(11, 500, tracking: 0.11)
            }
            // Everything at the sheet's gutter, the head's rules included.
            .foregroundStyle(theme.ink).padding(.vertical, 17)
            .frame(maxWidth: .infinity, alignment: .leading)
            .overlay(alignment: .top) { Rectangle().fill(theme.ink.opacity(0.34)).frame(height: 1) }
            .overlay(alignment: .bottom) { Rectangle().fill(theme.ink.opacity(0.34)).frame(height: 1) }
            VStack(alignment: .leading, spacing: 0) {
                question("How far could you run today?").padding(.top, 5)
                options(RunStart.far, f, theme) { far = .some($0) }.padding(.top, 23)
                question("And how often have you been running?").padding(.top, 38)
                options(RunStart.often, o, theme) { often = .some($0) }.padding(.top, 22).id("runstart-end")
            }
        }
    }

    private func question(_ t: String) -> some View {
        // text-wrap: balance — the two lines as even as the words allow.
        Text(Self.balanced(t)).studio(26, 300).foregroundStyle(app.theme.ink).frame(maxWidth: .infinity, alignment: .leading)
            .fixedSize(horizontal: false, vertical: true).accessibilityLabel(t).accessibilityAddTraits(.isHeader)
    }

    /// Two lines split at the word that leaves them nearest in length.
    static func balanced(_ t: String) -> String {
        let w = t.split(separator: " ").map(String.init)
        // About 22 characters fit a line at this size; a shorter question stays on one.
        guard w.count > 1, t.count > 22 else { return t }
        var best = 1
        var bestGap = Int.max
        for a in 1..<w.count {
            let left: Int = w[..<a].joined(separator: " ").count
            let right: Int = w[a...].joined(separator: " ").count
            let gap: Int = abs(left - right)
            if gap < bestGap { bestGap = gap; best = a }
        }
        let head: String = w[..<best].joined(separator: " ")
        let tail: String = w[best...].joined(separator: " ")
        return head + "\n" + tail
    }

    private func options(_ opts: [(v: Double, label: String)], _ on: Double?, _ theme: Theme, _ pick: @escaping (Double) -> Void) -> some View {
        VStack(spacing: 10) {
            ForEach(opts.indices, id: \.self) { i in
                let sel = on == opts[i].v
                Button { pick(opts[i].v) } label: {
                    Text(app.units.dose(opts[i].label).uppercased()).kicker().multilineTextAlignment(.center)
                        .foregroundStyle(sel ? theme.paper : theme.ink).padding(.horizontal, 20).padding(.vertical, 8)
                        .frame(maxWidth: .infinity).frame(minHeight: 48)
                        .background(Capsule().fill(sel ? theme.ink : .clear))
                        .overlay(Capsule().strokeBorder(theme.ink.opacity(sel ? 1 : 0.34), lineWidth: 1))
                        .contentShape(Capsule())
                }
                .buttonStyle(.studioTick)
                .accessibilityAddTraits(sel ? .isSelected : [])
            }
        }
    }
}

/// One session of the block: the logo's four tiles in turn (a square, then a corner rounded right
/// off). Done in ink, the next one in the accent with an ink edge, a missed one an outline, the
/// rest grey.
struct SessionTile: View {
    let mark: BlockRing.Mark
    let place: Int
    let theme: Theme
    var body: some View {
        GeometryReader { g in
            let s = min(g.size.width, g.size.height), k = place % 4
            let shape = UnevenRoundedRectangle(topLeadingRadius: k == 3 ? s : 1.5, bottomLeadingRadius: k == 2 ? s : 1.5,
                                               bottomTrailingRadius: 1.5, topTrailingRadius: k == 1 ? s : 1.5, style: .continuous)
            switch mark {
            case .done: shape.fill(theme.ink)
            case .next: shape.fill(Theme.acid).overlay(shape.strokeBorder(theme.mode == .white ? theme.ink : Color.clear, lineWidth: 1.5))
            case .missed: shape.strokeBorder(theme.ink.opacity(0.55), lineWidth: 1.2)
            case .ahead, .open: shape.fill(theme.ink.opacity(0.1))
            }
        }
        .accessibilityHidden(true)
    }
}

/// Plan my week: which days, about how long, and the week is made at once (Undo on the toast).
/// More choices opens the whole program page.
struct PlanWeekSheetView: View {
    @Environment(AppModel.self) private var app
    @State private var p: ProgramSetup? = nil

    var body: some View {
        let theme = app.theme
        let s = p ?? ProgramSetup(day: app.day, records: app.records, content: app.content)
        VStack(alignment: .leading, spacing: 0) {
            Text("Which days?").studio(22, 300, tracking: -0.4).foregroundStyle(theme.ink).padding(.top, 14)
            HStack(spacing: 5) {
                ForEach(ProgramSetup.weekdays, id: \.self) { d in
                    let on = s.days.contains(d)
                    box(String(d.prefix(1)), on, height: 62, theme) {
                        edit { x in x.days = ProgramSetup.weekdays.filter { ($0 == d) != x.days.contains($0) } }
                    }
                    .accessibilityLabel(d).accessibilityAddTraits(on ? .isSelected : [])
                }
            }
            .padding(.top, 12)
            Text("About how long?").studio(22, 300, tracking: -0.4).foregroundStyle(theme.ink).padding(.top, 26)
            HStack(spacing: 5) {
                ForEach(["30", "60", "90"], id: \.self) { t in
                    let on = !s.perDay && s.sessionLength == t
                    box(t, on, height: 62, theme) { edit { x in x.setPerDay(false); x.sessionLength = t } }
                        .accessibilityLabel("About \(t) minutes").accessibilityAddTraits(on ? .isSelected : [])
                }
            }
            .padding(.top, 12)
            if s.perDay { Text("Each day has its own length now. Picking one here sets them all.").studio(12.5, 500).foregroundStyle(theme.dim).padding(.top, 8) }
            NoGymRow(setup: s, theme: theme) { edit { $0.flags["bodyweightAll"] = !($0.flags["bodyweightAll"] ?? false) } }.padding(.top, 22)
            if s.flags["bodyweightAll"] == true { BarTick(on: s.bar, theme: theme) { edit { $0.bar.toggle() } }.padding(.top, 12).padding(.leading, 34) }
            PillButton(title: "Make my week", theme: theme, size: .wide) { make(s) }.padding(.top, 26)
                .disabled(s.days.isEmpty).opacity(s.days.isEmpty ? 0.4 : 1)
            Button {
                // What was picked here goes with you.
                if p != nil { app.write(s.saveWrites(day: app.day, records: app.records, content: app.content)) }
                app.sheet = nil; app.buildPage = .program
            } label: {
                Text("More choices").studio(13, 500).underline().foregroundStyle(theme.ink).frame(maxWidth: .infinity).tapArea(12)
            }
            .buttonStyle(.studio).padding(.top, 16).padding(.bottom, 6)
        }
    }

    private func box(_ t: String, _ on: Bool, height: CGFloat, _ theme: Theme, _ tap: @escaping () -> Void) -> some View {
        Button { Haptics.play(.tick); tap() } label: {
            Text(t).studio(17, 500).foregroundStyle(on ? theme.paper : theme.ink)
                .frame(maxWidth: .infinity).frame(height: height)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(on ? theme.ink : theme.ink.opacity(0.07)))
                .contentShape(Rectangle())
        }
        .buttonStyle(.studio)
    }

    private func edit(_ f: (inout ProgramSetup) -> Void) {
        var s = p ?? ProgramSetup(day: app.day, records: app.records, content: app.content)
        f(&s); p = s
    }

    /// The week made now: this week planned, or planned again when it is full. What it wrote can be undone.
    private func make(_ setup: ProgramSetup) {
        var s = setup
        s.weeks = 1
        var g = s.generate(day: app.day, records: app.records, content: app.content)
        // Full, or other days, lengths or kit than the week was made for: made again, not added to.
        if g.full || s.oldDays(day: app.day, records: app.records) || s.asksOther(than: ProgramSetup(day: app.day, records: app.records, content: app.content)) {
            let r = s.replan(day: app.day, records: app.records, content: app.content)
            if !r.failed || g.full { g = r }
        }
        if g.failed || g.writes.isEmpty { Haptics.play(.error); app.showToast(g.message, long: true); return }
        let before: [(key: String, value: JSONValue?)] = g.writes.map { (key: $0.key, value: app.records[$0.key]) }
        app.write(g.writes)
        Haptics.play(.success)
        app.sheet = nil
        app.showToast("New week made", undo: { app.write(before) })
    }
}

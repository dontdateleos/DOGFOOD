import SwiftUI
import AppCore
import Engine
import StoreCore

/* Plan (Tab.build; the tab was called Build): one page. The first screen (TabFront.swift): the week of the
   block, every session of it as a tile, and Goal, Skill and Weight, which open in the picture's place; every
   skill and the mobility test open under them. Injuries live on Recover, muscles and bests on Progress.
   Numbers and words come from AppCore's BuildScreen, PlanBoard, PlanTiles and BlockPage (PlanFront.swift). */
struct BuildView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.tabPeek) private var peek
    let topInset: CGFloat
    @State private var barTip: Int? = nil
    /// The small card opened in place: goal, skill or weight (-PMScreen planlow: Weight).
    @State private var open: String? = MotionShots.screen == "planlow" ? "weight" : nil

    var body: some View {
        let theme = app.theme.washed(.build)
        let s = app.buildModel(peek: peek)
        Group {
            switch app.buildPage {
            case .block: BlockPageView(topInset: topInset)
            case .skills(let c): SkillPageView(category: c, topInset: topInset)
            case .goal: goalPage(s)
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
        let mainGoal = s.board.goals.first
        return GeometryReader { geo in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    let pt = PlanTiles(screen: s, records: app.records)
                    first(s, pt, theme)
                    front(s, pt, theme).rise(2)
                    Spacer(minLength: 28)
                    Color.clear.frame(height: 80)
                }
                .frame(minHeight: geo.size.height - topInset, alignment: .top)
                .padding(.top, topInset)
            }
            .overlay(alignment: .top) { TabStrip(theme: theme, tab: .build, height: topInset) }
            .scrollIndicators(.hidden).contourScroll()
            // Pull down: Apple Health, the coach and the backup checked now.
            .refreshable { await NativeBridge.pullRefresh(app) }
        }
        .background { PageGround(theme: theme, tab: .build).ignoresSafeArea() }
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

    /// The first screen: the week of the block (or the days to the race), every session as a tile, Goal,
    /// Skill and Weight, and Plan my week. The week after a race it asks how that went.
    private func first(_ s: BuildScreen, _ pt: PlanTiles, _ theme: Theme) -> some View {
        let race = planRace, p = blockPage
        let f = PlanTiles.front(screen: s, tiles: pt, block: p, week: app.trainWeekModel, race: race.countdown, ask: race.ask)
        return TabFirst(theme: theme, tab: .build, front: f, topInset: topInset, opened: open != nil || race.ask != nil,
                        tapTitle: race.ask != nil ? nil : { app.buildPage = race.countdown != nil ? .goal : .block },
                        actionTap: { if race.ask == nil { app.buildPage = .block } },
                        actionButton: { if race.ask != nil { didNotRace() } else { app.sheet = .planWeek } }) {
            DateWords(line: app.day.dateLine, theme: theme.on(.build))
        } middle: {
            if let ask = race.ask {
                RaceAskForm(ask: ask, theme: theme).padding(18).modifier(TileGround(theme: theme)).padding(.horizontal, gutter)
            } else if let k = open {
                opened(k, s.board, pt, theme).padding(.horizontal, gutter).transition(.opacity)
            } else {
                VStack(spacing: 22) {
                    blockTiles(p, theme).frame(minHeight: 130, maxHeight: 290)
                    FrontNumbers(numbers: f.numbers.map(shown), theme: theme) { k in withAnimation(Motion.collapse.calm) { open = k } }
                }
                .transition(.opacity)
            }
        }
    }

    /// In your units.
    private func shown(_ n: TabFront.Number) -> TabFront.Number { var x = n; x.figure = app.units.dose(n.figure); x.label = app.units.dose(n.label); return x }

    private func didNotRace() {
        let r = RaceAsk.save(time: "", felt: nil, day: app.day, records: app.records, content: app.content)
        if r.refused { Haptics.play(.error) } else { app.write(r.goalWrites) }
        app.showToast(r.message)
    }

    /// The race and the long run, worked out once for the hero, the chart and the goal's page.
    private var planRace: PlanRace { app.model("planrace", peek: peek) { PlanRace(day: $0.day, records: $0.records, content: $0.content) } }
    private var blockPage: BlockPage { app.model("blockpage", peek: peek) { BlockPage(day: $0.day, records: $0.records, content: $0.content) } }


    /// Under the band: the race's weeks when one leads, the block session by session, Goal, Skill
    /// and Weight as small cards that open in place, every skill when asked for, the body guide.
    @ViewBuilder private func front(_ s: BuildScreen, _ pt: PlanTiles, _ theme: Theme) -> some View {
        let race = planRace, p = blockPage, b = s.board
        VStack(alignment: .leading, spacing: 8) {
            if race.ask == nil, let rc = race.countdown, !rc.weeks.isEmpty {
                RaceWeeksChart(rc: rc, theme: theme).padding(.bottom, 14)
            }
            if let t = race.soon {
                NoteCard(kicker: t.kicker, headline: app.units.dose(t.headline), theme: theme, id: "race-soon") {
                    NotePill(title: "Change the goal", theme: theme, filled: true) { Haptics.play(.tap); app.buildPage = .goals }
                    NotePill(title: "Keep it", theme: theme) { Haptics.play(.tap); withAnimation(Motion.collapse.calm) { app.write(t.keep) } }
                }
                .padding(.bottom, 14)
            }
            if let n = p.next { nextBlock(n, theme) }
            if app.planTab == 1 { allSkills(b, theme).padding(.top, 14) }
        }
        .padding(.horizontal, gutter).padding(.top, 6)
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

    /// Every session of the block as a tile, a column a week: done in ink, the next one white, a missed one an
    /// outline, the ones ahead faint. As large as the weeks leave room for. A tap opens the block.
    private func blockTiles(_ p: BlockPage, _ theme: Theme) -> some View {
        let none = p.ring.marks.isEmpty
        let weeks: [(foot: String, now: Bool, marks: [BlockRing.Mark])] = none
            ? (1...4).map { (foot: "Week \($0)", now: false, marks: [.open, .open, .open]) } : p.tiles.map { (foot: $0.foot, now: $0.now, marks: $0.marks) }
        let between: CGFloat = weeks.count > 6 ? 8 : 14, gap: CGFloat = 4
        return Button { Haptics.play(.tap); app.buildPage = .block } label: {
            GeometryReader { g in
                let grid = BlockPage.grid(weeks: weeks.count, most: weeks.map { $0.marks.count }.max() ?? 0, width: Double(g.size.width), height: Double(g.size.height) - 26, gap: Double(gap), between: Double(between))
                let n = CGFloat(max(1, weeks.count)), w = (g.size.width - between * (n - 1)) / n
                HStack(alignment: .top, spacing: between) {
                    ForEach(weeks.indices, id: \.self) { i in
                        let wk = weeks[i]
                        VStack(alignment: .leading, spacing: 0) {
                            // Over the tiles, where the lime is solid on any phone: under them they stood in its fade.
                            Text(wk.foot).studio(12, 500).foregroundStyle(theme.on(.build).ink).opacity(wk.now ? 1 : 0.7).lineLimit(1).minimumScaleFactor(0.5)
                                .frame(height: 16).padding(.bottom, 10)
                            tiles(wk.marks, across: grid.across, side: CGFloat(grid.side), gap: gap, theme.on(.build))
                        }
                        .frame(width: w, alignment: .leading)
                    }
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.studio)
        .padding(.horizontal, gutter + 2)
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel(none ? "Your block, nothing planned yet" : "Your block, \(p.tilesNote). " + p.tiles.map(\.spoken).joined(separator: ". "))
        .accessibilityHint("Opens the block")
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

    /// One of the three opened in place: a headline, a line or two, one button and one more way on.
    private func opened(_ key: String, _ b: PlanBoard, _ pt: PlanTiles, _ theme: Theme) -> some View {
        let o = PlanTiles.opened(key, board: b, tiles: pt), l = theme.lit
        return VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(o.label.uppercased()).studio(11, 500, tracking: 0.99).accessibilityAddTraits(.isHeader)
                Spacer()
                Button { withAnimation(Motion.collapse.calm) { open = nil } } label: {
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
        case "skill": withAnimation(Motion.collapse.calm) { app.planTab = app.planTab == 1 ? 0 : 1 }
        case "weight": app.settingsPath = ["bodymetrics"]; app.settingsOpen = true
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
    private func goalPage(_ s: BuildScreen) -> some View {
        let b = s.board
        let long = planRace.longRun
        return WashPage(topInset: topInset, back: { app.buildPage = nil }, scrollTo: LongRunSection.shotScroll) { top in
            BigPageTitle(theme: top, title: "Goal")
        } content: { theme in
            if let g = b.goals.first { goalHero(g, s, theme, top: 34) } else { noGoal(theme, top: 40) }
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
    private func noGoal(_ theme: Theme, top: CGFloat = 86) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("GOAL").studio(11, 500, tracking: 1.32)
            Text("No goal yet.").studio(40, 300, tracking: -1.2).padding(.top, 10)
            Text("Set one and Plan shows how close you are, with a date once the trend allows.").studio(14, 500).opacity(0.88)
                .fixedSize(horizontal: false, vertical: true).padding(.top, 12)
            PillButton(title: "Set a goal", theme: theme) { app.buildPage = .goals }.padding(.top, 18)
        }
        .foregroundStyle(theme.ink).padding(.horizontal, gutter).padding(.top, top)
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

/// The block week by week (owner, 1 January 2027): a row of tiles a week, this week's larger and its sessions listed
/// under them. A tap on another week lists that one's.
struct BlockPageView: View {
    @Environment(AppModel.self) private var app
    let topInset: CGFloat
    @Environment(\.dynamicTypeSize) private var textSize
    /// The week listed, by its place in the block; nil until one is tapped (this week).
    @State private var picked: Int? = MotionShots.screen == "blockweek" ? 0 : nil

    var body: some View {
        let b = app.model("blockpage") { BlockPage(day: $0.day, records: $0.records, content: $0.content) }
        let cards = b.cards, open = picked ?? cards.firstIndex(where: \.now) ?? 0
        WashPage(topInset: topInset, back: { app.buildPage = nil }) { top in
            BigPageTitle(theme: top, title: b.name)
            Text(b.line).studio(14, 500).lineSpacing(2).foregroundStyle(top.ink.opacity(0.8)).fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, gutter).padding(.top, 6)
        } content: { theme in
            VStack(alignment: .leading, spacing: 0) {
                VStack(spacing: 0) {
                    ForEach(Array(cards.enumerated()), id: \.offset) { i, c in week(i, c, open: i == open, theme).rise(min(i + 1, 4)) }
                }
                if open < b.weeks.count, open < cards.count { sessions(open, cards[open], b.weeks[open], theme).padding(.top, 20) }
                PlainRow(theme: theme, title: "All blocks") { app.pushTrack("blocks") }
                Rule(theme: theme)
            }
            .padding(.horizontal, gutter).padding(.top, 30)
        }
    }

    private func pick(_ i: Int) {
        Haptics.play(.tap)
        withAnimation(Motion.collapse.calm) { picked = i }
    }

    private func week(_ i: Int, _ c: BlockPage.WeekCard, open: Bool, _ theme: Theme) -> some View {
        Button { pick(i) } label: {
            HStack(spacing: 10) {
                Text(c.title.components(separatedBy: ", ").last == "easy" ? "Easy week" : c.title)
                    .studio(13, 500).foregroundStyle(open ? theme.ink : theme.dim).lineLimit(1).minimumScaleFactor(0.7)
                    .frame(width: 70, alignment: .leading)
                if c.marks.isEmpty {
                    Text(c.sub).studio(13, 500).foregroundStyle(theme.dim).frame(maxWidth: .infinity, alignment: .leading)
                } else {
                    HStack(spacing: c.marks.count > 5 ? 4 : 6) {
                        ForEach(Array(c.marks.enumerated()), id: \.offset) { k, m in SessionTile(mark: m, place: k, theme: theme.on(.build)) }
                    }
                }
            }
            .frame(height: open ? 52 : 30).padding(.vertical, open ? 5 : 7).contentShape(Rectangle())
        }
        .buttonStyle(.studio)
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(open ? [.isButton, .isSelected] : .isButton)
        .accessibilityLabel(c.spoken)
        .accessibilityHint(open ? "" : "Shows its sessions")
    }

    /// The week's sessions by day, then the average score and how much of the plan happened.
    private func sessions(_ i: Int, _ c: BlockPage.WeekCard, _ w: BlockPage.Week, _ theme: Theme) -> some View {
        let easy = w.easy, start = w.start, next = c.marks.contains(.next)
        let o = app.model("blockweek:\(i)") {
            BlockPage.WeekOpen(day: $0.day, records: $0.records, content: $0.content, start: start, week: i + 1, easy: easy, next: next)
        }
        return VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(o.rows.enumerated()), id: \.offset) { _, r in
                Rule(theme: theme)
                if let ts = r.timestamp {
                    Button { app.pushTrack("workout:\(r.date):\(ts)") } label: { row(r, theme) }
                        .buttonStyle(.studio)
                        .accessibilityElement(children: .ignore).accessibilityAddTraits(.isButton)
                        .accessibilityLabel(r.spoken).accessibilityHint("Opens the session")
                } else {
                    row(r, theme).accessibilityElement(children: .ignore).accessibilityLabel(r.spoken)
                }
            }
            if !o.foot.isEmpty {
                Rule(theme: theme)
                Text(o.foot).studio(13, 500).foregroundStyle(theme.dim).fixedSize(horizontal: false, vertical: true).padding(.top, 14).padding(.bottom, 20)
            }
        }
        .id(i).transition(.opacity)
    }

    private func row(_ r: BlockPage.WeekOpen.Row, _ theme: Theme) -> some View {
        HStack(spacing: 10) {
            Text(r.day).studio(13, 500).foregroundStyle(theme.dim).lineLimit(1).fixedSize().frame(minWidth: textSize > .large ? 54 : 44, alignment: .leading)
            Text(r.name).studio(16, 500).multilineTextAlignment(.leading).opacity(r.end == .missed ? 0.66 : 1)
            Spacer(minLength: 8)
            if !r.right.isEmpty { Text(r.right).studio(13, 500).foregroundStyle(r.end == .next ? theme.ink : theme.dim).lineLimit(1).fixedSize() }
            if r.timestamp != nil { RowChevron(theme: theme) }
        }
        .foregroundStyle(theme.ink).padding(.vertical, 8).frame(minHeight: 52).contentShape(Rectangle())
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
        WashPage(back: { app.buildPage = nil }, scrollTo: app.programMore ? "more-end" : app.programSport ? "sport-end" : nil) { top in
            BigPageTitle(theme: top, title: "Plan the week")
        } content: { theme in
            VStack(alignment: .leading, spacing: 0) {
                // Three rows, each one sentence that opens in place (2026-12-26): when, what, sport.
                Rule(theme: theme).padding(.top, 34)
                SummaryRow(theme: theme, label: "When", title: setup.whenTitle, sub: setup.whenSub, open: whenOpen) {
                    withAnimation(Motion.collapse.calm) { whenOpen.toggle() }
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
                    withAnimation(Motion.collapse.calm) { whatOpen.toggle() }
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
                    DisclosureRow(theme: theme, title: "More", open: more) { withAnimation(Motion.collapse.calm) { more.toggle() } }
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
                    withAnimation(Motion.collapse.calm) { sportOpen.toggle() }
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
                PillButton(title: "Make my week", theme: theme, size: .wide) { generate(setup) }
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
    /// The quiet row at a goal's foot, open: just keep it going, and where you are with your running.
    @State private var more = false
    /// The running starting point's answers, saved with the goals (nil: as saved).
    @State private var runFar: Double?? = nil
    @State private var runOften: Double?? = nil

    var body: some View {
        let theme = app.theme
        let list = goals ?? Goals.board(day: app.day, records: app.records)
        ZStack {
            // Two panes (the goal list and one goal's own page): opening a goal swaps the list for it.
            if let id = editing, !picking, let g = list.first(where: { $0.id == id }) {
                editor(g, list).transition(.opacity)
            } else {
                listPage(list, theme).transition(.opacity)
            }
        }
        .animation(Motion.sectionSlide.animation, value: editing)
        .animation(Motion.sectionSlide.animation, value: picking)
        .replanCover(app, host: .goals)
        .onAppear {
            // Plan's Change goal: straight to the main goal's numbers, or to what you want while there is none.
            guard app.goalChange, editing == nil else { return }
            app.goalChange = false
            var l = Goals.board(day: app.day, records: app.records)
            picking = l.isEmpty
            if l.isEmpty { l = Goals.adding(l) }
            goals = l; editing = Goals.sorted(l).first?.id
        }
        #if DEBUG
        .onAppear {
            // -PMScreen goaledit: the main goal open in the editor.
            if UserDefaults.standard.string(forKey: "PMScreen") == "goaledit", editing == nil {
                let l = Goals.board(day: app.day, records: app.records); goals = l; editing = l.first?.id
            }
            // -PMScreen runstart: the running goal open, scrolled to its starting point; goalrun: its page.
            let shot = UserDefaults.standard.string(forKey: "PMScreen") ?? ""
            if ["runstart", "goalrun"].contains(shot), editing == nil {
                let l = Goals.board(day: app.day, records: app.records); goals = l; editing = l.first { $0.type == "running" }?.id
                more = shot == "runstart"
            }
            // -PMScreen goalwant: what you want, with the lifts to pick from.
            if shot == "goalwant", editing == nil {
                let l = Goals.board(day: app.day, records: app.records); goals = l; editing = l.first?.id; picking = true
            }
        }
        #endif
    }

    private func open(_ id: UUID?) { editing = id; drafts = [:]; picking = false; more = false }

    /// The goals, or what one of them is for (`picking`).
    private func listPage(_ list: [Goals.Goal], _ theme: Theme) -> some View {
        WashPage(back: { back() }) { top in
            BigPageTitle(theme: top, title: picking ? "What do you want?" : "Goals")
        } content: { theme in
            VStack(alignment: .leading, spacing: 10) {
                if let id = editing, picking, let g = list.first(where: { $0.id == id }) {
                    wantStep(g, list, theme)
                } else {
                    Text("Up to 3. The main one shapes your week.").studio(13.5, 500).foregroundStyle(theme.ink).padding(.top, 2)
                    VStack(spacing: 0) {
                        ForEach(Goals.sorted(list)) { g in
                            PlainRow(theme: theme, title: goalTitle(g), sub: app.units.text(g.lane)) { open(g.id) }
                                .accessibilityLabel(goalVoice(g))
                        }
                        if list.count < 3 {
                            PlainRow(theme: theme, title: "Add a goal") {
                                let l = Goals.adding(list); goals = l
                                if let last = l.last { untouched.insert(last.id); open(last.id); picking = true }
                            }
                        }
                        Rule(theme: theme)
                    }
                    .padding(.top, 10)
                    PillButton(title: "Save goals", theme: theme, size: .wide) {
                        if saveAll(list, goalsToo: true) { leave() }
                    }
                    .padding(.top, 14)
                }
            }
            .padding(.horizontal, gutter).padding(.top, 34)
        }
    }

    /// Step one: what you want, as four plain choices. Picking one moves on to its page; a stronger lift
    /// asks which one first, in place.
    private func wantStep(_ g: Goals.Goal, _ list: [Goals.Goal], _ theme: Theme) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(Goals.wants, id: \.key) { w in
                let on = w.key == g.type
                VStack(alignment: .leading, spacing: 0) {
                    Button { pickWant(w.key, on: on, g, list) } label: {
                        VStack(alignment: .leading, spacing: 5) {
                            Text(w.title).studio(21, 400, tracking: -0.3)
                            Text(w.line).studio(13, 500).opacity(0.75)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 20).padding(.vertical, 18)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.studio)
                    .accessibilityLabel(w.title + ". " + w.line).accessibilityAddTraits(on ? .isSelected : [])
                    if on, w.key == "strength" { liftChoices(g, list).padding(.horizontal, 20).padding(.bottom, 10) }
                }
                .foregroundStyle(on ? theme.lit.words : theme.ink)
                .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(on ? theme.lit.ground : theme.paper))
            }
        }
    }

    private func pickWant(_ key: String, on: Bool, _ g: Goals.Goal, _ list: [Goals.Goal]) {
        Haptics.play(.tick)
        untouched.remove(g.id); chose = true
        if !on { drafts = [:]; update(g.id, list) { $0.changeType(key) } }
        // Get stronger opens its lifts here; anything else, or what it was already, goes on.
        withAnimation(Motion.sectionSlide.animation) { picking = key == "strength" && !on }
    }

    /// The lifts, and Pick one for me, under Get stronger.
    private func liftChoices(_ g: Goals.Goal, _ list: [Goals.Goal]) -> some View {
        let names: [String] = Goals.lifts(g.targetExercise) + [""]
        return VStack(spacing: 0) {
            ForEach(names, id: \.self) { l in
                let on: Bool = l == g.targetExercise
                let title: String = l.isEmpty ? "Pick one for me" : Words.sentence(l)
                Button { pickLift(l, g, list) } label: {
                    HStack {
                        Text(title).studio(16, 500)
                        Spacer(minLength: 8)
                        if on { TickMark().stroke(style: StrokeStyle(lineWidth: 1.8, lineCap: .round, lineJoin: .round)).frame(width: 18, height: 18) }
                    }
                    .frame(minHeight: 46).contentShape(Rectangle())
                    .overlay(alignment: .top) { Rectangle().opacity(0.22).frame(height: 1) }
                }
                .buttonStyle(.studio)
                .accessibilityLabel(title).accessibilityAddTraits(on ? .isSelected : [])
            }
        }
    }

    private func pickLift(_ l: String, _ g: Goals.Goal, _ list: [Goals.Goal]) {
        Haptics.play(.tick)
        untouched.remove(g.id); chose = true
        if l != g.targetExercise { drafts = [:]; update(g.id, list) { $0.targetExercise = l; $0.targetWeight = nil } }
        withAnimation(Motion.sectionSlide.animation) { picking = false }
    }

    /// The header's back: from a goal's form to the list, from the list off the page, saving what
    /// changed first (a refused save says why and stays).
    private func back() {
        // From what you want, back to the goal it is about (a goal just added has no page yet).
        if picking, let id = editing, !untouched.contains(id) { withAnimation(Motion.sectionSlide.animation) { picking = false }; return }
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

    /// One goal: what you want, the number huge, how far off it is, and the one switch. Then what else its
    /// kind asks (explosive work; a time and a race day), the quiet row, and Save. Words from AppCore's GoalFace.
    private func editor(_ g: Goals.Goal, _ list: [Goals.Goal]) -> some View {
        let face = GoalFace(g, today: app.day.today, records: app.records)
        return WashPage(back: { back() }, scrollTo: Self.shotScroll) { top in
            goalHead(face, top)
        } content: { theme in
            VStack(alignment: .leading, spacing: 0) {
                if let n = face.number { bigNumber(n, g, list, theme).padding(.top, 20) }
                Text(app.units.text(face.line)).studio(14, 500).foregroundStyle(theme.ink.opacity(0.78))
                    .fixedSize(horizontal: false, vertical: true).padding(.top, face.number == nil ? 30 : 8)
                if face.history.count > 2, let t = g.targetWeight { GoalClimb(history: face.history, target: t, ink: theme.ink).frame(height: 110).padding(.top, 26) }
                VStack(alignment: .leading, spacing: 0) { goalRows(g, list, theme) }.padding(.top, 30)
                Rule(theme: theme)
                goalLinks(g, list, theme).padding(.top, 6)
                PillButton(title: "Save", theme: theme, size: .wide) {
                    if saveAll(list, goalsToo: true) { leave() }
                }
                .padding(.top, 30)
            }
            .padding(.horizontal, gutter)
        }
    }

    private func goalHead(_ face: GoalFace, _ top: Theme) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            if let k = face.kicker { Text(k).studio(15, 500).opacity(0.78).padding(.leading, 1) }
            Text(face.title).studio(46, 300, tracking: -1.9).lineLimit(2).minimumScaleFactor(0.6).accessibilityAddTraits(.isHeader)
        }
        .foregroundStyle(top.ink).padding(.horizontal, gutter).padding(.top, 14)
    }

    /// The target itself, typed where it stands.
    private func bigNumber(_ n: GoalFace.Number, _ g: Goals.Goal, _ list: [Goals.Goal], _ theme: Theme) -> some View {
        let u = app.units
        let weight: Bool = n == .weight
        let shown: String = weight ? draft(g, "kg", g.targetWeight.map { JS.str(JS.round(u.shownWeight($0) * 10) / 10) } ?? "")
            : draft(g, "km", g.targetDistance.map { u.mi ? u.distanceNumber($0) : JS.str($0) } ?? "")
        let typed = Binding<String>(get: { shown }, set: { v in weight ? typeWeight(v, g, list) : typeDistance(v, g, list) })
        let size: CGFloat = shown.count > 5 ? 74 : 104
        return HStack(alignment: .firstTextBaseline, spacing: 8) {
            TextField("", text: typed, prompt: Text("0").foregroundColor(theme.ink.opacity(0.28)))
                .font(Inter.font(size, 300)).keyboardType(.decimalPad).tint(theme.ink).fixedSize()
                .accessibilityLabel(weight ? "Target weight, " + u.wSpoken : u.text("Target distance (km)"))
            Text(weight ? u.w : u.d).studio(30, 400).opacity(0.8).accessibilityHidden(true)
            Spacer(minLength: 0)
        }
        .foregroundStyle(theme.ink).frame(minHeight: 96)
    }

    private func typeWeight(_ v: String, _ g: Goals.Goal, _ list: [Goals.Goal]) {
        let u = app.units
        drafts["\(g.id)kg"] = v
        update(g.id, list) { $0.targetWeight = u.kg(fromInput: v, was: nil).flatMap { (1...600).contains($0) ? $0 : nil } }
    }
    /// Typed in your unit (km or miles), kept in km.
    private func typeDistance(_ v: String, _ g: Goals.Goal, _ list: [Goals.Goal]) {
        let u = app.units
        drafts["\(g.id)km"] = v
        update(g.id, list) { $0.targetDistance = u.mi ? u.km(fromInput: v) : Double(v.replacingOccurrences(of: ",", with: ".")) }
    }

    @ViewBuilder private func goalRows(_ g: Goals.Goal, _ list: [Goals.Goal], _ theme: Theme) -> some View {
        let fields = Goals.fields(g.type)
        if fields.contains("time") { timeRow(g, list, theme) }
        if fields.contains("date") {
            // A date picker, so the day can't be typed wrong (stored as yyyy-mm-dd, as before).
            Rule(theme: theme)
            dateRow("Race day", g.targetDate) { v in update(g.id, list) { $0.targetDate = v } }.padding(.vertical, 8)
        }
        SwitchRow(theme: theme, title: "Main goal", sub: Goals.roleLine(g.role), on: g.role == "main") {
            goals = Goals.setMain(list, g.id, g.role != "main")
        }
        if fields.contains("power") {
            SwitchRow(theme: theme, title: Goals.powerTitle, sub: Goals.powerLine, on: g.power) { update(g.id, list) { $0.power.toggle() } }
        }
        moreRow(g, list, theme)
    }

    private func timeRow(_ g: Goals.Goal, _ list: [Goals.Goal], _ theme: Theme) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Rule(theme: theme)
            HStack(spacing: 12) {
                Text("Target time").studio(18, 500)
                TextField("", text: Binding(get: { draft(g, "time", g.targetTime.map(Goals.timeText) ?? "") }, set: { v in
                    drafts["\(g.id)time"] = v; update(g.id, list) { $0.targetTime = Goals.raceTime(v, km: $0.targetDistance) }
                }), prompt: Text("Any").foregroundColor(theme.ink.opacity(0.45)))
                .font(Inter.font(18, 500)).multilineTextAlignment(.trailing).keyboardType(.numbersAndPunctuation).frame(minHeight: 44)
                .accessibilityLabel("Target time, hours, minutes and seconds")
            }
            .foregroundStyle(theme.ink).padding(.vertical, 8)
            if badTime(g) { Text("Type it as 25:20, or 1:45:30").studio(13, 500).foregroundStyle(theme.bad).padding(.bottom, 10) }
        }
    }

    /// What is rarely changed: just keep it going (a goal beside others), and where you are with your running.
    @ViewBuilder private func moreRow(_ g: Goals.Goal, _ list: [Goals.Goal], _ theme: Theme) -> some View {
        let runs: Bool = g.type == "running", beside: Bool = list.count > 1
        if runs || beside {
            let sub: String = [runs ? "Your running now" : nil, beside ? "just keep it going" : nil].compactMap { $0 }.joined(separator: ", ")
            FoldRow(theme: theme, title: "More", sub: sentenceCase(sub), open: more) {
                withAnimation(Motion.collapse.calm) { more.toggle() }
            }
            if more {
                VStack(alignment: .leading, spacing: 0) {
                    if beside {
                        SwitchRow(theme: theme, title: Goals.keepTitle, sub: Goals.keepLine, on: g.role == "maintenance") {
                            goals = Goals.setKeeping(list, g.id, g.role != "maintenance")
                        }
                    }
                    if runs { RunStartPanel(far: $runFar, often: $runOften).padding(.bottom, 30) }
                }
                .transition(.opacity)
            }
        }
    }

    private func goalLinks(_ g: Goals.Goal, _ list: [Goals.Goal], _ theme: Theme) -> some View {
        HStack {
            QuietLink(title: "Change what you want", color: theme.ink) {
                withAnimation(Motion.sectionSlide.animation) { picking = true }
            }
            Spacer(minLength: 8)
            if list.count > 1 {
                // One tap, with Undo (Back saves the list as it stands).
                QuietLink(title: "Remove", color: theme.ink.opacity(0.72)) {
                    let before = list
                    goals = Goals.removing(list, g.id); open(nil)
                    app.showToast("Goal removed", undo: { goals = before })
                }
                .accessibilityLabel("Remove this goal")
            }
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
            Text(label).studio(18, 500)
            Spacer(minLength: 8)
            if let d = picked {
                DatePicker("", selection: Binding(get: { d }, set: { set(f.string(from: $0)) }), in: min(d, Date())..., displayedComponents: .date)
                    .labelsHidden().tint(app.theme.ink)
                Button { set(nil) } label: { LinkLabel("Clear").foregroundStyle(app.theme.ink) }
                    .buttonStyle(.studio).padding(.leading, 12)
            } else {
                Button { set(f.string(from: Date().addingTimeInterval(56 * 86_400))) } label: {
                    LinkLabel("Pick a date").foregroundStyle(app.theme.ink)
                }
                .buttonStyle(.studio)
            }
        }
        .frame(minHeight: 44)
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
            // In Studio Black, on Plan's glow, they are the tab's lime.
            case .done: shape.fill(theme.ground != nil && theme.mode == .black ? Tab.build.band : theme.ink)
            // On Plan's lime the accent would not show: the next one is white.
            case .next where theme.ground != nil: shape.fill(Color.white)
            case .next: shape.fill(Theme.acid).overlay(shape.strokeBorder(theme.mode == .white ? theme.ink : Color.clear, lineWidth: 1.5))
            case .missed: shape.strokeBorder(theme.ink.opacity(0.55), lineWidth: 1.2)
            case .ahead, .open: shape.fill(theme.ink.opacity(theme.ground != nil ? 0.15 : 0.1))
            }
        }
        .accessibilityHidden(true)
    }
}

/// Plan my week, a page of its own: which days, about how long, and the week is made at once (Undo on the
/// toast). More choices opens the whole program page.
struct PlanWeekView: View {
    @Environment(AppModel.self) private var app
    @State private var p: ProgramSetup? = nil

    var body: some View {
        let s = p ?? ProgramSetup(day: app.day, records: app.records, content: app.content)
        WashPage(back: { app.sheet = nil }) { top in
            BigPageTitle(theme: top, title: "Plan my week")
            Text(s.weekLine).studio(14, 500).foregroundStyle(top.ink.opacity(0.8)).fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, gutter).padding(.top, 6)
        } content: { theme in
            VStack(alignment: .leading, spacing: 0) {
                Text("Which days?").studio(24, 300, tracking: -0.5).padding(.top, 38).accessibilityAddTraits(.isHeader)
                days(s, theme).padding(.top, 16)
                Text("About how long?").studio(24, 300, tracking: -0.5).padding(.top, 42).accessibilityAddTraits(.isHeader)
                lengths(s, theme).padding(.top, 4)
                if s.perDay { Text("Each day has its own length now. Picking one here sets them all.").studio(13, 500).foregroundStyle(theme.dim).padding(.top, 8) }
                rows(s, theme).padding(.top, 34)
                PillButton(title: "Make my week", theme: theme, size: .wide) { make(s) }.padding(.top, 30)
                    .disabled(s.days.isEmpty).opacity(s.days.isEmpty ? 0.4 : 1)
            }
            .foregroundStyle(theme.ink).padding(.horizontal, gutter)
        }
    }

    private func days(_ s: ProgramSetup, _ theme: Theme) -> some View {
        HStack(spacing: 0) {
            ForEach(ProgramSetup.weekdays, id: \.self) { d in
                let on = s.days.contains(d)
                Button { Haptics.play(.tick); edit { x in x.days = ProgramSetup.weekdays.filter { ($0 == d) != x.days.contains($0) } } } label: {
                    Text(String(d.prefix(1))).studio(15, 500).foregroundStyle(on ? (theme.mode == .white ? Color.white : Color(hex: 0x111111)) : theme.ink)
                        .frame(width: 44, height: 44).background(Circle().fill(on ? theme.ink : theme.ink.opacity(0.09))).contentShape(Circle())
                }
                .buttonStyle(.studio)
                .accessibilityLabel(d).accessibilityAddTraits(on ? .isSelected : [])
                if d != ProgramSetup.weekdays.last { Spacer(minLength: 0) }
            }
        }
    }

    private func lengths(_ s: ProgramSetup, _ theme: Theme) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 0) {
            ForEach(["30", "60", "90"], id: \.self) { t in
                let on = !s.perDay && s.sessionLength == t
                Button { Haptics.play(.tick); edit { x in x.setPerDay(false); x.sessionLength = t } } label: {
                    Text(t).studio(58, 300, tracking: -2).opacity(on ? 1 : 0.34).fixedSize().frame(minHeight: 66).contentShape(Rectangle())
                }
                .buttonStyle(.studio)
                .accessibilityLabel("About \(t) minutes").accessibilityAddTraits(on ? .isSelected : [])
                Spacer(minLength: 8)
            }
            Text("min").studio(20, 400).foregroundStyle(theme.dim).fixedSize().accessibilityHidden(true)
        }
    }

    @ViewBuilder private func rows(_ s: ProgramSetup, _ theme: Theme) -> some View {
        let home: Bool = s.flags["bodyweightAll"] == true
        SwitchRow(theme: theme, title: "No gym", sub: "Bodyweight only", on: home) { edit { $0.flags["bodyweightAll"] = !home } }
        if home { BarTick(on: s.bar, theme: theme) { edit { $0.bar.toggle() } }.padding(.top, 4).padding(.bottom, 18) }
        PlainRow(theme: theme, title: "More choices") {
            // What was picked here goes with you.
            if p != nil { app.write(s.saveWrites(day: app.day, records: app.records, content: app.content)) }
            app.sheet = nil; app.buildPage = .program
        }
        Rule(theme: theme)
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

/// A lift's best over time climbing to its target: the line so far, and dots to where it is going.
private struct GoalClimb: View {
    let history: [Double], target: Double
    let ink: Color
    var body: some View {
        GeometryReader { g in
            let lo = min(history.min() ?? 0, target), hi = max(history.max() ?? 1, target), span = max(hi - lo, 0.1)
            let top: CGFloat = 6, w = g.size.width, h = g.size.height - 12
            let y = { (v: Double) in top + h * CGFloat(1 - (v - lo) / span) }
            let step: CGFloat = w * 0.72 / CGFloat(max(1, history.count - 1))
            let at: [CGPoint] = history.indices.map { i in CGPoint(x: step * CGFloat(i), y: y(history[i])) }
            Path { p in p.move(to: CGPoint(x: 0, y: y(target))); p.addLine(to: CGPoint(x: w, y: y(target))) }
                .stroke(ink.opacity(0.5), style: StrokeStyle(lineWidth: 1.8, lineCap: .round, dash: [0.5, 6]))
            SmoothLine(at: at).stroke(ink, style: StrokeStyle(lineWidth: 2.2, lineCap: .round, lineJoin: .round))
            if let last = at.last {
                if (history.last ?? 0) < target {
                    Path { p in p.move(to: last); p.addLine(to: CGPoint(x: w - 2, y: y(target))) }
                        .stroke(ink.opacity(0.45), style: StrokeStyle(lineWidth: 2, lineCap: .round, dash: [0.5, 6]))
                }
                Circle().fill(ink).frame(width: 10, height: 10).position(last)
            }
        }
        .accessibilityHidden(true)
    }
}

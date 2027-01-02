import SwiftUI
import AppCore
import Engine
import StoreCore

/* Build › Body › Strength and Mobility: every ladder as a lane (renderSkillBoard), easiest to
   hardest, and a skill's own page (SkillNow: the level you are on, this week, what is next, one
   button) with the whole ladder, the line under it and the progress box behind All five levels. Ticking a rung and "Work on …" edit the picker's draft (skillPickerState), which
   is written with the goals (saveGoalsFromForm) once, when the page closes. "Advance to …"
   (advanceSkillLevel) moves the saved level up one, says "Level advanced" and celebrates the new
   level once (skill:<category>:<skill>:<level>). The mobility test lives on Plan (Skills & tests). What
   every line says comes from AppCore's SkillBoard, GoalSave and MobilityAssessment. */
struct SkillPageView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.accessibilityReduceMotion) private var reduce
    let category: String
    let topInset: CGFloat
    @State private var open = false
    @State private var legend = false
    /// The picker's draft; seeded from the goals standing today when the page opens.
    @State private var draft: SkillBoard.Draft? = nil
    @State private var result = ""
    /// A rung ticked or Work on changed since the last save: the sheet's close saves.
    @State private var dirty = false

    var body: some View {
        let theme = app.theme
        let b = SkillBoard(category: category, day: app.day, records: app.records, content: app.content, draft: draft)
        ZStack {
            WashPage(topInset: topInset, back: { if !app.skillFromPlan { app.planTab = 1 }; app.buildPage = nil; app.skillFromPlan = false }) { top in
                BigPageTitle(theme: top, title: category == "exercise" ? "Strength skills" : "Mobility skills")
                Text(b.lanes.contains(where: \.active) ? "Two at a time. One fits in each session." : "Pick up to two to work on. One fits in each session.")
                    .studio(14, 500).foregroundStyle(top.ink.opacity(0.8)).fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, gutter).padding(.top, 6)
            } content: { theme in
                VStack(alignment: .leading, spacing: 0) {
                    let going = b.lanes.filter(\.active)
                    if !going.isEmpty {
                        HStack(alignment: .top, spacing: 22) {
                            ForEach(going, id: \.key) { l in large(b, l, theme) }
                            if going.count == 1 { Color.clear.frame(maxWidth: .infinity, maxHeight: 1) }
                        }
                        .padding(.bottom, 30)
                    }
                    ForEach(b.lanes.filter { !$0.active }, id: \.key) { l in lane(b, l, theme) }
                    Rule(theme: theme)
                    DisclosureRow(theme: theme, title: "Where do these progressions come from?", open: legend) {
                        withAnimation(Motion.collapse.calm) { legend.toggle() }
                    }
                    .frame(minHeight: 58)
                    if legend {
                        Text(SkillBoard.legend[category] ?? "").studio(12, 500).lineSpacing(5).foregroundStyle(theme.dim)
                            .padding(.bottom, 14).transition(.opacity)
                    }
                    // #goalResult takes no room until a save writes to it (the sheet's close saves).
                    if !result.isEmpty {
                        Text(result).studio(12, 500).foregroundStyle(theme.ink).fixedSize(horizontal: false, vertical: true)
                            .padding(.top, 8)
                    }
                    Color.clear.frame(height: 20)
                }
                .padding(.horizontal, gutter).padding(.top, 24)
            }
            .accessibilityHidden(open)
            if open, let k = b.current, let sheet = b.sheet(k), let now = b.now(k) {
                SkillSheet(sheet: sheet, now: now, category: category, topInset: topInset,
                           tick: { level in draft = b.tick(k, level: level); dirty = true },
                           toggle: { toggle(k, b) },
                           advanced: {
                               // The draft follows the saved level up, so a later save keeps the advance.
                               var d = draft ?? b.draft
                               if let li = d.entries[k]?.levelIndex { d.entries[k]?.levelIndex = li + 1; draft = d }
                           },
                           practise: { slot, type in practise(k, slot, type) },
                           close: {
                               withAnimation(reduce ? nil : Motion.sheetOut.animation) { open = false }
                               saveIfChanged()
                           })
                    .transition(reduce ? AnyTransition.opacity : AnyTransition.move(edge: .trailing)).zIndex(2)
            }
        }
        .onChange(of: open) { _, o in app.barCovered = o }
        .onDisappear { app.barCovered = false; saveIfChanged() }
        .onAppear {
            // A ladder tapped on Plan opens straight on its page.
            if let k = app.skillOpen {
                app.skillOpen = nil
                let b0 = SkillBoard(category: category, day: app.day, records: app.records, content: app.content)
                draft = b0.pick(k); open = true
            }
        }
        #if DEBUG
        .onAppear {
            // -PMScreen skillsheet: Deep Squat's page open on Mobility.
            // skilllevels: the same with every level open.
            if ["skillsheet", "skilllevels"].contains(UserDefaults.standard.string(forKey: "PMScreen") ?? "") { draft = b.pick("deepsquat"); open = true }
        }
        #endif
    }

    private func toggle(_ k: String, _ b: SkillBoard) {
        if let d = b.toggleActive(k) { draft = d; dirty = true }
        else { Haptics.play(.error); app.showToast("Two skills at a time. Untick one first.") }
    }

    /// Do it now: what was ticked is saved first, then the log opens with the skill in it. Waits where the
    /// save has a new week to show.
    private func practise(_ k: String, _ slot: String, _ type: String) {
        if saveIfChanged() { return }
        let today: String = app.day.today
        if type == "mobility" {
            app.stretchSeed = SkillPractice.row(skill: k, category: category, records: app.records, today: today, content: app.content)
        }
        app.openLog(date: today, slot: slot, type: type)
    }

    /// The draft as it stands now, saved once (the goals and both pickers together). True when a replan
    /// is up to be read.
    @discardableResult private func saveIfChanged() -> Bool {
        guard dirty else { return false }
        dirty = false
        return save(SkillBoard(category: category, day: app.day, records: app.records, content: app.content, draft: draft))
    }

    private func save(_ b: SkillBoard) -> Bool {
        let other = SkillBoard.Draft.seed(category: category == "exercise" ? "mobility" : "exercise", records: app.records, today: app.day.today, content: app.content)
        let ex = category == "exercise" ? b.draft : other, mob = category == "exercise" ? other : b.draft
        let sg = SkillBoard.goals(ex, content: app.content) + SkillBoard.goals(mob, content: app.content)
        let r = GoalSave.save(Goals.board(day: app.day, records: app.records), skillGoals: sg, day: app.day, records: app.records, content: app.content)
        if r.refused { Haptics.play(.error); app.showToast(r.toasts.first ?? ""); dirty = true; return true }
        result = r.result
        Haptics.play(.success)
        return app.saveGoals(r)
    }

    private func show(_ b: SkillBoard, _ l: SkillBoard.Lane) {
        draft = b.pick(l.key)
        if UIAccessibility.isReduceMotionEnabled { open = true } else { withAnimation(.sheetIn) { open = true } }
    }

    /// One being worked on: its figure, the level you are on and how far up that is.
    private func large(_ b: SkillBoard, _ l: SkillBoard.Lane, _ theme: Theme) -> some View {
        let now = b.now(l.key)
        return Button { show(b, l) } label: {
            VStack(alignment: .leading, spacing: 0) {
                if let id = SkillFigure.id(l.label) {
                    FigureView(id: id, animate: false, theme: theme).aspectRatio(1, contentMode: .fit).frame(maxWidth: .infinity)
                }
                Text(l.label).studio(23, 300, tracking: -0.5).lineLimit(1).minimumScaleFactor(0.6).padding(.top, 8)
                if let now {
                    Text(now.now.text).studio(13, 500).foregroundStyle(theme.dim).lineLimit(2).multilineTextAlignment(.leading).padding(.top, 3)
                    LevelBars(levels: now.levels, level: now.level, ink: theme.ink, height: 5).padding(.top, 11)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading).foregroundStyle(theme.ink).contentShape(Rectangle())
        }
        .buttonStyle(.studio)
        .accessibilityElement(children: .ignore).accessibilityAddTraits(.isButton)
        .accessibilityLabel(l.spoken)
    }

    private func lane(_ b: SkillBoard, _ l: SkillBoard.Lane, _ theme: Theme) -> some View {
        Button { show(b, l) } label: {
            VStack(spacing: 0) {
                Rule(theme: theme)
                HStack(spacing: 14) {
                    Group {
                        if let id = SkillFigure.id(l.label) { FigureView(id: id, small: true, animate: false, theme: theme) } else { Color.clear }
                    }
                    .frame(width: 50, height: 50)
                    Text(l.label).studio(16, 500).lineLimit(1).minimumScaleFactor(0.7)
                    Spacer(minLength: 8)
                    Text(l.done > 0 ? "Level \(l.done) of \(l.rungs)" : l.tier).studio(13, 500).foregroundStyle(theme.dim)
                    RowChevron(theme: theme)
                }
                .foregroundStyle(theme.ink).frame(minHeight: 62)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.studio)
        .accessibilityElement(children: .ignore).accessibilityAddTraits(.isButton)
        .accessibilityLabel(l.spoken)
    }
}

/// A skill's picture, where there is a true one: nothing is drawn for the rest.
enum SkillFigure {
    static func id(_ label: String) -> String? {
        let name = label.replacingOccurrences(of: "*", with: "").trimmingCharacters(in: .whitespaces)
        return Figures.bundled?.idFor(name)
    }
}

/// A bar a level: done, the one you are on, and the rest.
struct LevelBars: View {
    let levels: Int, level: Int
    let ink: Color
    var height: CGFloat = 6
    var body: some View {
        HStack(spacing: levels > 7 ? 5 : 8) {
            ForEach(0..<levels, id: \.self) { i in
                Capsule().fill(ink.opacity(i < level - 1 ? 1 : i == level - 1 ? 0.55 : 0.16)).frame(height: height)
            }
        }
        .accessibilityHidden(true)
    }
}

/// One skill: its level, what to do now, this week, what is next and one button; then every level, opening
/// in place to the whole ladder (its tier, Working on, every rung, the lines under them, Progress).
struct SkillSheet: View {
    @Environment(AppModel.self) private var app
    let sheet: SkillBoard.Sheet
    let now: SkillNow
    let category: String
    let topInset: CGFloat
    /// A rung tapped (its index on the ladder), the Work on box, a level advanced.
    let tick: (Int) -> Void
    let toggle: () -> Void
    let advanced: () -> Void
    /// The slot and the kind of log that holds it today.
    let practise: (String, String) -> Void
    let close: () -> Void
    @State private var all = false

    #if DEBUG
    private static let allShot = UserDefaults.standard.string(forKey: "PMScreen") == "skilllevels"
    #else
    private static let allShot = false
    #endif

    var body: some View {
        WashPage(topInset: topInset, back: close, scrollTo: Self.allShot ? "skill-foot" : nil) { top in
            head(top)
        } content: { theme in
            VStack(alignment: .leading, spacing: 0) {
                front(theme)
                FoldRow(theme: theme, title: now.allTitle, open: all) {
                    withAnimation(Motion.collapse.calm) { all.toggle() }
                }
                if all { content(theme).padding(.bottom, 26).transition(.opacity) }
                Rule(theme: theme)
                button(theme).padding(.top, 28)
                Color.clear.frame(height: 1).id("skill-foot")
            }
            .padding(.horizontal, gutter)
        }
        .onAppear { if Self.allShot { all = true } }
    }

    private func head(_ top: Theme) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(now.title).studio(46, 300, tracking: -1.9).lineLimit(2).minimumScaleFactor(0.6).accessibilityAddTraits(.isHeader)
            Text(now.levelLine).studio(14, 500).opacity(0.78).padding(.top, 4)
            if let id = SkillFigure.id(now.title) {
                FigureView(id: id, animate: true, theme: top).frame(width: 250, height: 250).frame(maxWidth: .infinity).padding(.top, 6)
            }
            LevelBars(levels: now.levels, level: now.level, ink: top.ink).padding(.top, 18)
        }
        .foregroundStyle(top.ink).padding(.horizontal, gutter).padding(.top, 14)
    }

    private func front(_ theme: Theme) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(now.nowLabel).studio(13, 500).foregroundStyle(theme.dim).padding(.top, 34)
            Text(now.now.text).studio(31, 300, tracking: -0.9).fixedSize(horizontal: false, vertical: true).padding(.top, 3)
            if let d = now.now.dose { Text(app.units.dose(d)).studio(15, 500).foregroundStyle(theme.ink.opacity(0.78)).padding(.top, 5) }
            week(theme).padding(.top, 26)
            if let n = now.next { nextRow(n, theme).padding(.top, 18) } else { Color.clear.frame(height: 22) }
        }
        .foregroundStyle(theme.ink)
    }

    private func week(_ theme: Theme) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("This week").studio(13, 500).foregroundStyle(theme.dim)
            Text(now.week).studio(34, 300, tracking: -1).padding(.top, 2)
            Text(now.need).studio(13, 500).foregroundStyle(theme.ink.opacity(0.78)).lineSpacing(2)
                .fixedSize(horizontal: false, vertical: true).padding(.top, 5)
        }
        .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 20).padding(.vertical, 17)
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(theme.ink.opacity(0.05)))
        .accessibilityElement(children: .combine)
    }

    private func nextRow(_ n: SkillNow.Move, _ theme: Theme) -> some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text("Next").studio(13, 500).foregroundStyle(theme.dim)
                Text(n.text).studio(16, 500).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            if let d = n.dose { Text(app.units.dose(d)).studio(13, 500).foregroundStyle(theme.dim).multilineTextAlignment(.trailing) }
        }
        .padding(.vertical, 12)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private func button(_ theme: Theme) -> some View {
        if let t = now.button {
            PillButton(title: t, theme: theme, size: .wide) {
                switch now.act {
                case .advance: advance()
                case .doIt(let slot, let type): practise(slot, type)
                case .workOn: toggle()
                case .none: break
                }
            }
        }
    }

    private func content(_ theme: Theme) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            if !sheet.tier.isEmpty { Text("Difficulty: " + sheet.tier.lowercased()).studio(13, 500).foregroundStyle(theme.dim).padding(.top, 8) }
            Button {
                toggle()
            } label: {
                HStack(spacing: 20) {
                    TickCircle(on: sheet.active, theme: theme)
                    Text(sheet.activeLabel.uppercased()).kicker()
                    Spacer(minLength: 0)
                }
                .foregroundStyle(theme.ink).frame(minHeight: 44).contentShape(Rectangle())
            }
            .buttonStyle(.studioTick).padding(.top, 14)
            .accessibilityAddTraits(sheet.active ? .isSelected : [])
            // What to do here, and how many skills are going: one quiet line over the levels.
            Text(sheet.note.components(separatedBy: " \u{00B7} ").joined(separator: ". ") + ".").studio(13, 500).foregroundStyle(theme.dim)
                .fixedSize(horizontal: false, vertical: true).padding(.top, 10)
            // The level you are on: the last rung done, its number in an ink circle.
            let current: Int? = sheet.rungs.lastIndex { $0.done && !$0.gate }
            VStack(alignment: .leading, spacing: 0) {
                ForEach(sheet.rungs.indices, id: \.self) { i in
                    let r = sheet.rungs[i]
                    if r.gate { rung(r, theme) }
                    else {
                        Button { tick(i) } label: { rung(r, theme, current: current == i).contentShape(Rectangle()) }
                            .buttonStyle(.studioTick)
                            .accessibilityAddTraits(current == i ? [.isSelected] : [])
                    }
                }
            }
            .padding(.top, 14)
            if let a = sheet.aside { note(a, theme).padding(.top, 8) }
            if let d = sheet.deloadNote { note(d, theme).padding(.top, 8) }
            if let p = sheet.progress { progress(p, theme).padding(.top, 16) }
        }
    }

    private func rung(_ r: SkillBoard.Rung, _ theme: Theme, current: Bool = false) -> some View {
        HStack(alignment: .center, spacing: 14) {
            Text(r.num).studio(16, 500, tracking: -0.64)
                .foregroundStyle(current ? theme.paper : theme.ink)
                .frame(width: 30, height: 30)
                .background(Circle().fill(current ? theme.ink : Color.clear))
                .frame(width: 34)
            // The level's name, then its dose on a quieter line of its own.
            VStack(alignment: .leading, spacing: 2) {
                Text(r.text).studio(16, 500, tracking: -0.64).fixedSize(horizontal: false, vertical: true)
                if let t = r.target, !t.isEmpty {
                    Text(app.units.dose(t)).studio(13, 400).foregroundStyle(theme.dim).fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 0)
        }
        .foregroundStyle(theme.ink).padding(.vertical, 4).frame(minHeight: 46)
        .accessibilityElement(children: .combine)
        .accessibilityValue(current ? "current level" : (r.done ? "done" : ""))
    }

    /// .score-note: a 2 pt rule, 11 pt in, 13 pt text on 19.5 pt lines.
    private func note(_ t: String, _ theme: Theme) -> some View { note(Text(t), theme) }
    private func note(_ t: Text, _ theme: Theme) -> some View {
        HStack(spacing: 11) {
            Rectangle().fill(theme.ink.opacity(0.34)).frame(width: 2)
            t.studio(13, 500).lineSpacing(3.8).foregroundStyle(theme.ink).fixedSize(horizontal: false, vertical: true).padding(.vertical, 1)
            Spacer(minLength: 0)
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private func progress(_ p: SkillBoard.Progress, _ theme: Theme) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Rule(theme: theme)
            HStack {
                Text("PROGRESS").kicker()
                Spacer()
            }
            .foregroundStyle(theme.ink).padding(.top, 17)
            // The level itself is marked above.
            if p.subNote == nil || p.advance != nil { note(p.note, theme).padding(.top, 14) }
            // The forecast (.skg-forecast): the panel's conclusion, under a rule, its tail dimmed.
            if let f = p.forecast {
                VStack(alignment: .leading, spacing: 0) {
                    Rule(theme: theme)
                    note(Text(f.lead + " ") + Text(f.tail).foregroundColor(theme.ink.opacity(0.58)), theme).padding(.top, 6)
                }
                .padding(.top, 7)
            }
            if let s = p.subNote { note(s, theme).padding(.top, 4) }
            if let a = p.advance {
                Button { advance() } label: {
                    Text("ADVANCE TO \(a.uppercased())").kicker().foregroundStyle(theme.ink).multilineTextAlignment(.center)
                        .padding(.horizontal, 16).frame(maxWidth: .infinity).frame(minHeight: 48)
                        .overlay(Capsule().strokeBorder(theme.ink.opacity(0.34), lineWidth: 1)).contentShape(Capsule())
                }
                .buttonStyle(.studio).padding(.top, 8)
            }
        }
    }

    private func advance() {
        guard let a = SkillBoard.advance(skill: sheet.key, category: category, day: app.day, records: app.records) else {
            Haptics.play(.error); app.showToast("Could not update. Try again."); return
        }
        app.write([a.write])
        advanced()
        app.showToast("Level advanced")
        app.celebrateOnce(a.celebrate)
    }
}

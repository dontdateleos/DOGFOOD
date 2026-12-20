import SwiftUI
import AppCore
import Engine
import StoreCore

/* Build › Body › Strength and Mobility: every ladder as a lane (renderSkillBoard), easiest to
   hardest, and a lane's sheet (openSkillSheet) with the whole ladder, the line under it and the
   progress box. Ticking a rung and "Work on …" edit the picker's draft (skillPickerState), which
   is written with the goals (saveGoalsFromForm) once, when the sheet closes. "Advance to …"
   (advanceSkillLevel) moves the saved level up one, says "Level advanced" and celebrates the new
   level once (skill:<category>:<skill>:<level>). The mobility test lives on Plan (Skills & tests). What
   every line says comes from AppCore's SkillBoard, GoalSave and MobilityAssessment. */
struct SkillPageView: View {
    @Environment(AppModel.self) private var app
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
            BigPage(theme: theme, band: Tab.build.band, title: category == "exercise" ? "Strength" : "Mobility", topInset: topInset,
                    back: { if !app.skillFromPlan { app.planTab = 1 }; app.buildPage = nil; app.skillFromPlan = false }) {
                VStack(alignment: .leading, spacing: 0) {
                    if category == "mobility" {
                        HStack(spacing: 14) {
                            Text("MOBILITY SKILLS").studio(11, 500, tracking: 0.99)
                            Spacer(minLength: 8)
                            Text(b.summary).studio(12, 500)
                        }
                        .foregroundStyle(theme.ink).frame(height: 44)
                    }
                    Rule(theme: theme)
                    DisclosureRow(theme: theme, title: "Where do these progressions come from?", open: legend) {
                        withAnimation(Motion.collapse.animation) { legend.toggle() }
                    }
                    .frame(minHeight: 58)
                    if legend {
                        Text(SkillBoard.legend[category] ?? "").studio(12, 500).lineSpacing(5).foregroundStyle(theme.dim)
                            .padding(.bottom, 14).transition(.opacity)
                    }
                    Rule(theme: theme)
                    ForEach(b.lanes.indices, id: \.self) { i in lane(b, b.lanes[i], theme) }
                    // #goalResult takes no room until a save writes to it (the sheet's close saves).
                    if !result.isEmpty {
                        Text(result).studio(12, 500).foregroundStyle(theme.ink).fixedSize(horizontal: false, vertical: true)
                            .padding(.top, 8)
                    }
                    Color.clear.frame(height: 20)
                }
                .padding(.horizontal, gutter).padding(.top, category == "mobility" ? 52 : 74)
            }
            .blur(radius: open ? 6 : 0)
            if open, let k = b.current, let s = b.sheet(k) {
                SkillSheet(sheet: s, category: category,
                           tick: { level in draft = b.tick(k, level: level); dirty = true },
                           toggle: {
                               if let d = b.toggleActive(k) { draft = d; dirty = true }
                               else { Haptics.play(.error); app.showToast("Two skills at a time \u{2014} untick one first") }
                           },
                           advanced: {
                               // The draft follows the saved level up, so a later save keeps the advance.
                               var d = draft ?? b.draft
                               if let li = d.entries[k]?.levelIndex { d.entries[k]?.levelIndex = li + 1; draft = d }
                           },
                           close: {
                               withAnimation(Motion.sheetOut.animation) { open = false }
                               saveIfChanged()
                           })
                    .transition(.move(edge: .bottom)).zIndex(2)
            }
        }
        .onChange(of: open) { _, o in app.barCovered = o }
        .onDisappear { app.barCovered = false; saveIfChanged() }
        .onAppear {
            // A ladder tapped on Plan opens straight on its sheet.
            if let k = app.skillOpen {
                app.skillOpen = nil
                let b0 = SkillBoard(category: category, day: app.day, records: app.records, content: app.content)
                draft = b0.pick(k); open = true
            }
        }
        #if DEBUG
        .onAppear {
            // -PMScreen skillsheet: Deep Squat's sheet open on Mobility.
            if UserDefaults.standard.string(forKey: "PMScreen") == "skillsheet" { draft = b.pick("deepsquat"); open = true }
        }
        #endif
    }

    /// The draft as it stands now, saved once (the goals and both pickers together).
    private func saveIfChanged() {
        guard dirty else { return }
        dirty = false
        save(SkillBoard(category: category, day: app.day, records: app.records, content: app.content, draft: draft))
    }

    private func save(_ b: SkillBoard) {
        let other = SkillBoard.Draft.seed(category: category == "exercise" ? "mobility" : "exercise", records: app.records, today: app.day.today, content: app.content)
        let ex = category == "exercise" ? b.draft : other, mob = category == "exercise" ? other : b.draft
        let sg = SkillBoard.goals(ex, content: app.content) + SkillBoard.goals(mob, content: app.content)
        let r = GoalSave.save(Goals.board(day: app.day, records: app.records), skillGoals: sg, day: app.day, records: app.records, content: app.content)
        if r.refused { Haptics.play(.error); app.showToast(r.toasts.first ?? ""); dirty = true; return }
        app.write(r.writes)
        result = r.result
        Haptics.play(.success)
        app.showToast(r.toasts[0])
        if r.toasts.count > 1 {
            let t = r.toasts[1]
            Task { @MainActor in try? await Task.sleep(for: .milliseconds(900)); app.showToast(t, long: true) }
        }
    }

    private func lane(_ b: SkillBoard, _ l: SkillBoard.Lane, _ theme: Theme) -> some View {
        Button {
            draft = b.pick(l.key)
            if UIAccessibility.isReduceMotionEnabled { open = true } else { withAnimation(.sheetIn) { open = true } }
        } label: {
            VStack(spacing: 0) {
                HStack(spacing: 0) {
                    Text(l.label).studio(13, 500).lineLimit(1).truncationMode(.tail).frame(width: 150, alignment: .leading)
                    Spacer(minLength: 8)
                    HStack(spacing: l.active ? 9.5 : 10) {
                        ForEach(0..<l.rungs, id: \.self) { i in
                            let on = i < l.done
                            Capsule().fill(on ? theme.ink : theme.ink.opacity(0.3)).frame(width: on ? 2 : 1.5, height: on ? 15 : 8)
                        }
                    }
                    .frame(width: 110, alignment: .leading)
                    Spacer(minLength: 8)
                    (Text(l.tier) + Text(l.done > 0 ? " \u{00B7} L\(l.done)" : "")).studio(13, 400).foregroundStyle(theme.dim)
                        .frame(width: 70, alignment: .trailing)
                }
                .foregroundStyle(theme.ink).frame(minHeight: 44)
                Rule(theme: theme)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.studio)
        .accessibilityLabel(l.spoken)
    }
}

/// One ladder: the title and its tier, Working on, every rung, the line under them, Progress.
struct SkillSheet: View {
    @Environment(AppModel.self) private var app
    let sheet: SkillBoard.Sheet
    let category: String
    /// A rung tapped (its index on the ladder), the Work on box, a level advanced.
    let tick: (Int) -> Void
    let toggle: () -> Void
    let advanced: () -> Void
    let close: () -> Void

    var body: some View {
        let theme = app.theme
        GeometryReader { geo in
            ZStack(alignment: .bottom) {
                // The scrim (#skillSheet::before): rgba(12,13,11,.35) over the page, which is blurred 6 pt.
                Color(red: 12 / 255, green: 13 / 255, blue: 11 / 255).opacity(0.35).ignoresSafeArea().onTapGesture(perform: close)
                    .accessibilityElement().accessibilityLabel("Close").accessibilityAddTraits(.isButton).accessibilityAction { close() }
                VStack(spacing: 0) {
                    HStack(spacing: 14) {
                        Text(sheet.title).studio(30, 300, tracking: -1.5).lineLimit(1).minimumScaleFactor(0.7)
                        if !sheet.tier.isEmpty {
                            Text(sheet.tier).studio(30, 300, tracking: -1.5).padding(.horizontal, 10).lineBox(42)
                                .overlay(Capsule().strokeBorder(theme.ink.opacity(0.34), lineWidth: 1))
                        }
                        Spacer(minLength: 8)
                        CloseButton(theme: theme, action: close).accessibilityLabel("Close")
                    }
                    .foregroundStyle(theme.ink).padding(.horizontal, gutter).frame(height: 80)
                    .background(theme.bandOf(Tab.build.band))
                    Rule(theme: theme)
                    ScrollView {
                        content(theme).padding(.horizontal, gutter).padding(.bottom, 40)
                    }
                    .scrollIndicators(.hidden)
                    .background(alignment: .top) {
                        LinearGradient(colors: [theme.bandOf(Tab.build.band), theme.paper], startPoint: .top, endPoint: .bottom).frame(height: 90)
                    }
                }
                .frame(height: geo.size.height - 217 + geo.safeAreaInsets.bottom)
                .background(theme.paper)
            }
            .ignoresSafeArea(edges: .bottom)
        }
    }

    private func content(_ theme: Theme) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Button {
                Haptics.play(.tick); toggle()
            } label: {
                HStack(spacing: 20) {
                    TickCircle(on: sheet.active, theme: theme)
                    Text(sheet.activeLabel.uppercased()).studio(11, 500, tracking: 0.5)
                    Spacer(minLength: 0)
                }
                .foregroundStyle(theme.ink).contentShape(Rectangle())
            }
            .buttonStyle(.studioTick).padding(.top, 44)
            .accessibilityAddTraits(sheet.active ? .isSelected : [])
            // The level you are on: the last rung done, its number in an ink circle.
            let current: Int? = sheet.rungs.lastIndex { $0.done && !$0.gate }
            VStack(alignment: .leading, spacing: 0) {
                ForEach(sheet.rungs.indices, id: \.self) { i in
                    let r = sheet.rungs[i]
                    if r.gate { rung(r, theme) }
                    else {
                        Button { Haptics.play(.tick); tick(i) } label: { rung(r, theme, current: current == i).contentShape(Rectangle()) }
                            .buttonStyle(.studioTick)
                            .accessibilityAddTraits(current == i ? [.isSelected] : [])
                    }
                }
            }
            .padding(.top, 26)
            // "Tick the hardest level you can do" and "1 of 2 skills active": two facts, two lines.
            ForEach(Array(sheet.note.components(separatedBy: " \u{00B7} ").enumerated()), id: \.offset) { i, line in
                note(line, theme).padding(.top, i == 0 ? 9 : 4)
            }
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
                Text("PROGRESS").studio(12, 500)
                Spacer()
                Text(p.shown).studio(12, 500)
            }
            .foregroundStyle(theme.ink).padding(.top, 17)
            // The bar (.skg-bar) draws nothing in the Studio look: no fill and no track.
            note(p.levelText, theme).padding(.top, 25)
            note(p.note, theme).padding(.top, 4)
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
            Haptics.play(.error); app.showToast("Could not update \u{2014} try again"); return
        }
        app.write([a.write])
        advanced()
        app.showToast("Level advanced")
        app.celebrateOnce(a.celebrate)
    }
}

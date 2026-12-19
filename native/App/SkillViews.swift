import SwiftUI
import AppCore
import Engine
import StoreCore

/* Build › Body › Strength and Mobility: every ladder as a lane (renderSkillBoard), easiest to
   hardest, and a lane's sheet (openSkillSheet) with the whole ladder, the line under it and the
   progress box. Ticking a rung and "Work on …" edit the picker's draft (skillPickerState), which
   "Save skill goals & assessment" writes with the goals (saveGoalsFromForm). "Advance to …"
   (advanceSkillLevel) moves the saved level up one, says "Level advanced" and celebrates the new
   level once (skill:<category>:<skill>:<level>). Mobility ends with its assessment's head. What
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
    @State private var assessing = false

    var body: some View {
        let theme = app.theme
        let b = SkillBoard(category: category, day: app.day, records: app.records, content: app.content, draft: draft)
        ZStack {
            BigPage(theme: theme, band: Tab.build.band, title: category == "exercise" ? "Strength" : "Mobility", topInset: topInset,
                    back: { app.buildPage = app.skillFromPlan ? nil : .body; app.skillFromPlan = false }) {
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
                    Button { withAnimation(Motion.collapse.animation) { legend.toggle() } } label: {
                        HStack(spacing: 10) {
                            Image(systemName: "arrowtriangle.right.fill").font(.system(size: 8)).rotationEffect(.degrees(legend ? 90 : 0))
                            Text("Where do these progressions come from?").studio(13, 500)
                            Spacer(minLength: 0)
                        }
                        .foregroundStyle(theme.ink).frame(height: 58).contentShape(Rectangle())
                    }
                    .buttonStyle(.studioTick)
                    if legend {
                        Text(SkillBoard.legend[category] ?? "").studio(12, 500).lineSpacing(5).foregroundStyle(theme.dim)
                            .padding(.bottom, 14).transition(.opacity)
                    }
                    Rule(theme: theme)
                    ForEach(b.lanes.indices, id: \.self) { i in lane(b, b.lanes[i], theme) }
                    // #saveFunctionBtn: the goals and both pickers, saved together.
                    PillButton(title: "Save skill goals & assessment", theme: theme, height: 40, padding: 16, size: 12, tracking: 1.08) { save(b) }
                        .padding(.top, 38)
                    // #goalResult takes no room until a save writes to it.
                    if !result.isEmpty {
                        Text(result).studio(12, 500).foregroundStyle(theme.ink).fixedSize(horizontal: false, vertical: true)
                            .padding(.top, 8)
                    }
                    Color.clear.frame(height: 20)
                    if category == "mobility" { assessmentHead(theme) }
                }
                .padding(.horizontal, gutter).padding(.top, category == "mobility" ? 52 : 74)
            }
            .blur(radius: open ? 6 : 0)
            if open, let k = b.current, let s = b.sheet(k) {
                SkillSheet(sheet: s, category: category,
                           tick: { level in draft = b.tick(k, level: level) },
                           toggle: {
                               if let d = b.toggleActive(k) { draft = d }
                               else { Haptics.play(.error); app.showToast("Two skills at a time \u{2014} untick one first") }
                           },
                           advanced: {
                               // The draft follows the saved level up, so a later save keeps the advance.
                               var d = draft ?? b.draft
                               if let li = d.entries[k]?.levelIndex { d.entries[k]?.levelIndex = li + 1; draft = d }
                           },
                           close: { withAnimation(Motion.sheetOut.animation) { open = false } })
                    .transition(.move(edge: .bottom)).zIndex(2)
            }
        }
        .onChange(of: open) { _, o in app.barCovered = o }
        .onDisappear { app.barCovered = false }
        .fullScreenCover(isPresented: $assessing) {
            MobilityAssessmentView { assessing = false }.environment(app)
        }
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
            // -PMScreen assessment: Mobility's assessment sheet.
            if UserDefaults.standard.string(forKey: "PMScreen") == "assessment" { assessing = true }
        }
        #endif
    }

    /// The assessment's head (#mobilityAssessmentToggleHeader): where you stand, and the way in.
    private func assessmentHead(_ theme: Theme) -> some View {
        let m = MobilityAssessment(day: app.day, records: app.records, content: app.content)
        return HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 15) {
                Text("MOBILITY ASSESSMENT").studio(12, 500, tracking: 0.72)
                Text(m.summary).studio(13, 500).fixedSize(horizontal: false, vertical: true)
            }
            .padding(.top, 16)
            Spacer(minLength: 8)
            Button { assessing = true } label: {
                Text(m.label.uppercased()).studio(12, 500, tracking: 1.2).padding(.horizontal, 12).frame(height: 36)
                    .overlay(Capsule().strokeBorder(theme.ink.opacity(0.3), lineWidth: 1)).contentShape(Capsule())
            }
            .buttonStyle(.studio).padding(.top, 6)
        }
        .foregroundStyle(theme.ink).padding(.bottom, 6)
        .contentShape(Rectangle()).onTapGesture { assessing = true }
    }

    private func save(_ b: SkillBoard) {
        let other = SkillBoard.Draft.seed(category: category == "exercise" ? "mobility" : "exercise", records: app.records, today: app.day.today, content: app.content)
        let ex = category == "exercise" ? b.draft : other, mob = category == "exercise" ? other : b.draft
        let sg = SkillBoard.goals(ex, content: app.content) + SkillBoard.goals(mob, content: app.content)
        let r = GoalSave.save(Goals.board(day: app.day, records: app.records), skillGoals: sg, day: app.day, records: app.records, content: app.content)
        if r.refused { Haptics.play(.error); app.showToast(r.toasts.first ?? ""); return }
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
                    Text(l.label.uppercased()).studio(12, 500).lineLimit(1).truncationMode(.tail).frame(width: 150, alignment: .leading)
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
                .foregroundStyle(theme.ink).frame(height: 44)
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
                VStack(spacing: 0) {
                    HStack(spacing: 14) {
                        Text(sheet.title).studio(30, 300, tracking: -1.5).lineLimit(1).minimumScaleFactor(0.7)
                        if !sheet.tier.isEmpty {
                            Text(sheet.tier).studio(30, 500, tracking: -1.5).padding(.horizontal, 10).frame(height: 42)
                                .overlay(Capsule().strokeBorder(theme.ink.opacity(0.34), lineWidth: 1))
                        }
                        Spacer(minLength: 8)
                        CloseButton(theme: theme, size: 42, action: close).accessibilityLabel("Close")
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
            VStack(alignment: .leading, spacing: 0) {
                ForEach(sheet.rungs.indices, id: \.self) { i in
                    let r = sheet.rungs[i]
                    if r.gate { rung(r, theme) }
                    else {
                        Button { Haptics.play(.tick); tick(i) } label: { rung(r, theme).contentShape(Rectangle()) }
                            .buttonStyle(.studioTick)
                    }
                }
            }
            .padding(.top, 26)
            note(sheet.note, theme).padding(.top, 9)
            if let a = sheet.aside { note(a, theme).padding(.top, 8) }
            if let d = sheet.deloadNote { note(d, theme).padding(.top, 8) }
            if let p = sheet.progress { progress(p, theme).padding(.top, 16) }
        }
    }

    private func rung(_ r: SkillBoard.Rung, _ theme: Theme) -> some View {
        HStack(alignment: .center, spacing: 14) {
            Text(r.num).studio(16, 500, tracking: -0.64).frame(width: 34)
            (Text(r.text) + Text(r.target.map { " " + $0 } ?? "")).studio(16, 500, tracking: -0.64)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .foregroundStyle(theme.ink).padding(.vertical, 4).frame(minHeight: 46)
        .accessibilityElement(children: .combine)
        .accessibilityValue(r.done ? "done" : "")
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
                    Text("ADVANCE TO \(a.uppercased())").studio(12, 500, tracking: 1.08).foregroundStyle(theme.ink).multilineTextAlignment(.center)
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

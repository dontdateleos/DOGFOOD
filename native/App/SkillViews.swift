import SwiftUI
import AppCore
import Engine
import StoreCore

/* Build › Body › Strength and Mobility: every ladder as a lane (renderSkillBoard), easiest to
   hardest, and a lane's sheet (openSkillSheet) with the whole ladder, the line under it and the
   progress box. "Advance to …" (advanceSkillLevel) moves the saved level up one, says "Level
   advanced" and celebrates the new level once (skill:<category>:<skill>:<level>). What every line
   says comes from AppCore's SkillBoard. */
struct SkillPageView: View {
    @Environment(AppModel.self) private var app
    let category: String
    let topInset: CGFloat
    @State private var open: String? = nil
    @State private var legend = false

    var body: some View {
        let theme = app.theme
        let b = SkillBoard(category: category, day: app.day, records: app.records, content: app.content)
        ZStack {
            BigPage(theme: theme, band: Tab.build.band, title: category == "exercise" ? "Strength" : "Mobility", topInset: topInset,
                    back: { app.buildPage = .body }) {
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
                    ForEach(b.lanes.indices, id: \.self) { i in lane(b.lanes[i], theme) }
                }
                .padding(.horizontal, gutter).padding(.top, category == "mobility" ? 52 : 74)
            }
            if let k = open, let s = b.sheet(k) {
                SkillSheet(sheet: s, category: category) { withAnimation(Motion.sheetOut.animation) { open = nil } }
                    .transition(.move(edge: .bottom)).zIndex(2)
            }
        }
        #if DEBUG
        .onAppear {
            // -PMScreen skillsheet: Deep Squat's sheet open on Mobility.
            if UserDefaults.standard.string(forKey: "PMScreen") == "skillsheet" { open = "deepsquat" }
        }
        #endif
    }

    private func lane(_ l: SkillBoard.Lane, _ theme: Theme) -> some View {
        Button {
            if UIAccessibility.isReduceMotionEnabled { open = l.key } else { withAnimation(.sheetIn) { open = l.key } }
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
    let close: () -> Void

    var body: some View {
        let theme = app.theme
        GeometryReader { geo in
            ZStack(alignment: .bottom) {
                theme.ink.opacity(0.35).ignoresSafeArea().onTapGesture(perform: close)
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
            HStack(spacing: 20) {
                TickCircle(on: sheet.active, theme: theme)
                Text(sheet.activeLabel.uppercased()).studio(11, 500, tracking: 0.5)
            }
            .foregroundStyle(theme.ink).padding(.top, 44)
            VStack(alignment: .leading, spacing: 0) {
                ForEach(sheet.rungs.indices, id: \.self) { i in rung(sheet.rungs[i], theme) }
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

    private func note(_ t: String, _ theme: Theme) -> some View {
        HStack(spacing: 12) {
            Rectangle().fill(theme.ink.opacity(0.34)).frame(width: 2)
            Text(t).studio(13, 500).foregroundStyle(theme.ink).fixedSize(horizontal: false, vertical: true)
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
        app.showToast("Level advanced")
        app.celebrateOnce(a.celebrate)
    }
}

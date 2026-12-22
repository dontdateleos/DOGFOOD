import SwiftUI
import AppCore
import Engine
import StoreCore

/* Body › Mobility's assessment sheet (#mobilityAssessmentSheet): the note about when to rate,
   eleven lanes with the open one's rungs under it ("None of these yet" is 0), the count, the
   knee-to-wall test that sets the Ankles rung, and Save. A rise of two rungs or more on a domain
   rated before asks for Save to be held (confirmInPlace, hold mode). What each line says comes
   from AppCore's MobilityAssessment. */
struct MobilityAssessmentView: View {
    @Environment(AppModel.self) private var app
    let close: () -> Void
    @State private var draft: MobilityAssessment.Draft? = nil
    @State private var left = ""
    @State private var right = ""
    @State private var result = ""
    /// Hold to confirm: armed, and how far the hold has filled (0…1).
    @State private var armed = false
    @State private var fill: Double = 0
    @State private var armedAt = Date.distantPast
    /// Back with ratings not saved: asked first.
    @State private var confirmLeave = false

    var body: some View {
        let theme = app.theme
        let m = MobilityAssessment(day: app.day, records: app.records, content: app.content)
        let d = draft ?? m.draft
        SheetPage(theme: theme, band: Tab.build.band, title: "Mobility assessment", back: { back(m) }, swipeBack: false) {
            VStack(alignment: .leading, spacing: 0) {
                note(MobilityAssessment.note, theme).padding(.top, 16).padding(.bottom, 12)
                Rule(theme: theme)
                ForEach(Array(m.lanes(d).enumerated()), id: \.offset) { i, l in
                    lane(l, theme) { withAnimation(Motion.collapse.animation) { draft = m.open(d, i) } }
                    if l.open { rungs(m, d, l, theme) }
                }
                Text(m.count(d).uppercased()).kicker().foregroundStyle(theme.ink)
                    .frame(maxWidth: .infinity).multilineTextAlignment(.center).padding(.top, 8)
                ktw(m, d, theme).padding(.top, 26)
                saveButton(m, d, theme).padding(.top, 14)
                if !result.isEmpty {
                    note(result, theme).padding(.top, 8)
                }
            }
            .padding(.horizontal, gutter)
        }
        .confirmationDialog("Leave without saving?", isPresented: $confirmLeave, titleVisibility: .visible) {
            Button("Discard ratings", role: .destructive) { close() }
            Button("Keep rating", role: .cancel) {}
        } message: { Text("The ratings you made here are not saved yet.") }
        .onAppear {
            if draft == nil {
                draft = m.draft
                left = MobilityAssessment.ktwText(m.draft, left: true); right = MobilityAssessment.ktwText(m.draft, left: false)
            }
        }
    }

    /// Back: straight out when nothing changed, else asked first.
    private func back(_ m: MobilityAssessment) {
        let start = m.draft
        let changed = (draft?.scores ?? start.scores) != start.scores
            || left != MobilityAssessment.ktwText(start, left: true) || right != MobilityAssessment.ktwText(start, left: false)
        if changed { confirmLeave = true } else { close() }
    }

    private func note(_ t: String, _ theme: Theme) -> some View {
        HStack(spacing: 11) {
            Rectangle().fill(theme.ink.opacity(0.34)).frame(width: 2)
            Text(t).studio(13, 500).lineSpacing(3.8).foregroundStyle(theme.ink).fixedSize(horizontal: false, vertical: true).padding(.vertical, 1)
            Spacer(minLength: 0)
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    /// A domain's lane: its name, five cells filled to the score, and the statement ticked.
    private func lane(_ l: MobilityAssessment.Lane, _ theme: Theme, tap: @escaping () -> Void) -> some View {
        Button { Haptics.play(.tick); tap() } label: {
            VStack(spacing: 0) {
                // The name and the five cells, then what the rung says on its own line, in full.
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 0) {
                        Text(l.name).studio(13, 500).lineLimit(1).frame(width: 93, alignment: .leading)
                        HStack(spacing: 9) {
                            ForEach(0..<l.cells, id: \.self) { j in
                                let on = (l.score ?? 0) > j
                                Capsule().fill(theme.ink.opacity(on ? 1 : 0.3)).frame(width: 2, height: on ? 16 : 9)
                            }
                        }
                        Spacer(minLength: 0)
                    }
                    if !l.at.isEmpty {
                        Text(Dose.tidy(l.at)).studio(13, 400).foregroundStyle(theme.dim)
                            .fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                .foregroundStyle(theme.ink).padding(.vertical, 8).frame(minHeight: 44)
                Rule(theme: theme)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.studio)
        .accessibilityLabel(l.spoken)
        .accessibilityAddTraits(l.open ? .isSelected : [])
    }

    /// The open domain's rungs: 0 "None of these yet", then its five statements.
    private func rungs(_ m: MobilityAssessment, _ d: MobilityAssessment.Draft, _ l: MobilityAssessment.Lane, _ theme: Theme) -> some View {
        let texts = ["None of these yet"] + (m.tests[l.domain] ?? [])
        return VStack(alignment: .leading, spacing: 0) {
            ForEach(texts.indices, id: \.self) { lvl in
                let chosen = d.scores[l.domain] == lvl
                Button {
                    Haptics.play(.tick)
                    withAnimation(Motion.collapse.animation) { draft = m.rate(d, lvl) }
                } label: {
                    HStack(alignment: .center, spacing: 14) {
                        // The chosen rung's number sits in an ink circle.
                        Text("\(lvl)").studio(16, 500, tracking: -0.64)
                            .foregroundStyle(chosen ? theme.paper : theme.ink)
                            .frame(width: 30, height: 30)
                            .background(Circle().fill(chosen ? theme.ink : Color.clear))
                            .frame(width: 34)
                        Text(Dose.tidy(texts[lvl])).studio(16, 500, tracking: -0.64).fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                    }
                    .foregroundStyle(theme.ink).padding(.vertical, 4).frame(minHeight: 46).contentShape(Rectangle())
                }
                .buttonStyle(.studioTick)
                .accessibilityAddTraits(chosen ? [.isSelected] : [])
            }
        }
        .padding(.vertical, 8)
    }

    /// The knee-to-wall test: left and right in cm; the weaker side sets the Ankles rung.
    private func ktw(_ m: MobilityAssessment, _ d: MobilityAssessment.Draft, _ theme: Theme) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Knee-to-wall test").studio(14, 500)
            Text(Dose.tidy(MobilityAssessment.ktwHelp)).studio(12, 500).lineSpacing(3).opacity(0.75).fixedSize(horizontal: false, vertical: true).padding(.top, 4)
            HStack(spacing: 12) {
                field("Left", $left, theme) { draft = m.setKTW(draft ?? d, left: true, $0) }
                field("Right", $right, theme) { draft = m.setKTW(draft ?? d, left: false, $0) }
            }
            .padding(.top, 10)
            Text(Dose.tidy(MobilityAssessment.ktwReadout(d))).studio(12, 500).opacity(0.85).fixedSize(horizontal: false, vertical: true).padding(.top, 8)
        }
        .foregroundStyle(theme.ink)
    }

    private func field(_ label: String, _ text: Binding<String>, _ theme: Theme, changed: @escaping (String) -> Void) -> some View {
        HStack(spacing: 9) {
            Text(label.uppercased()).studio(11, 500, tracking: 0.99)
            TextField("", text: text)
                .font(Inter.font(16, 500)).keyboardType(.decimalPad).padding(.horizontal, 10)
                .frame(height: 44).overlay(alignment: .bottom) { Rectangle().fill(theme.ink.opacity(0.34)).frame(height: 1) }
                .onChange(of: text.wrappedValue) { _, v in
                    // The boxes being filled as the sheet opens is not a change.
                    let shown: String = draft.map { MobilityAssessment.ktwText($0, left: label == "Left") } ?? v
                    if v != shown { changed(v) }
                }
                .accessibilityLabel("\(label), cm")
            Text("CM").kicker().opacity(0.7)
        }
        .frame(maxWidth: .infinity)
    }

    /// Save, or once armed by a jump, "Hold to confirm": held for 1.6 s it saves; left 4 s it stands down.
    private func saveButton(_ m: MobilityAssessment, _ d: MobilityAssessment.Draft, _ theme: Theme) -> some View {
        let label = armed ? "Hold to confirm" : "Save assessment"
        return Text(label.uppercased()).kicker()
            .foregroundStyle(armed ? theme.paper : theme.ink)
            .frame(maxWidth: .infinity).frame(height: 44)
            .background {
                if armed {
                    GeometryReader { g in
                        ZStack(alignment: .leading) {
                            Capsule().fill(theme.ink)
                            Rectangle().fill(theme.paper.opacity(0.25)).frame(width: g.size.width * fill)
                        }
                        .clipShape(Capsule())
                    }
                }
            }
            .overlay(Capsule().strokeBorder(armed ? theme.bad : theme.ink.opacity(0.34), lineWidth: 1))
            .contentShape(Capsule())
            .onTapGesture { if !armed { save(m, d) } }
            .onLongPressGesture(minimumDuration: 1.6, maximumDistance: 30) {
                guard armed else { return }
                Haptics.play(.thud); armed = false; fill = 0
                commit(m, d)
            } onPressingChanged: { pressing in
                guard armed else { return }
                if pressing { withAnimation(.linear(duration: 1.6)) { fill = 1 } } else if armed { withAnimation(.easeOut(duration: 0.2)) { fill = 0 } }
            }
            .accessibilityAddTraits(.isButton)
            .accessibilityHint(armed ? "Hold to save the jump, or use the Confirm action" : "")
            .accessibilityAction(named: "Confirm") {
                guard armed else { save(m, d); return }
                Haptics.play(.thud); armed = false; fill = 0
                commit(m, d)
            }
    }

    private func save(_ m: MobilityAssessment, _ d: MobilityAssessment.Draft) {
        if let named = m.jumps(d) {
            result = MobilityAssessment.jumpText(named)
            Haptics.play(.warning)
            armed = true; fill = 0
            let at = Date(); armedAt = at
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(AppModel.undoSeconds))
                // Armed and then left alone: it stands down and says what is still ticked.
                if armed && armedAt == at && fill == 0 { armed = false; result = MobilityAssessment.notSavedText(named) }
            }
            return
        }
        commit(m, d)
    }

    private func commit(_ m: MobilityAssessment, _ d: MobilityAssessment.Draft) {
        app.write(m.save(d))
        Haptics.play(.success)
        app.showToast("Assessment saved")
        close()
    }
}

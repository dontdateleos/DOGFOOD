import SwiftUI
import AppCore

/* A day's session on Train, on the plain page: when and how long, its name, the one button that starts or
   opens it, the smaller buttons, and what is in it or what you did (PlanCardBack.swift). The day's main
   session has its name and button on the first screen (DayLead) and opens to what is in it there (LeadMore). */
struct DayFace: Equatable {
    var id: String
    /// "Today \u{00B7} 44 min \u{00B7} 4 lifts".
    var label: String
    var title: String
    var lines: [TodayCard.Line]
    var setsDone = 0, setsTotal = 0
    /// A lift's name opens How to.
    var lifts = false
    /// The lifts can be changed here.
    var edits = false
    /// Under the list, when it is the plan and not what was logged ("As planned").
    var note = ""
    /// The coach's words for the session, over the list.
    var said = ""
    var spoken: String
    /// Its printed square on the first screen.
    var stamp: Stamp? = nil
    var opens: Bool { !lines.isEmpty || !said.isEmpty }
}

/// One of a session's buttons.
struct DayButton {
    enum Look { case main, plain }
    var title: String, spoken: String
    var look: Look = .plain
    var action: () -> Void
}

/// A session with what can be done to it.
struct DayItem {
    var face: DayFace
    var main: DayButton?
    var more: [DayButton]
    /// Logs today's lifts as they stand, when nothing has been entered.
    var planned: (() -> Void)?
}

/// The session's name, and its main button across from it.
struct DayHead: View {
    let item: DayItem
    let theme: Theme
    /// While a day is swapped, the question in place of the day.
    var asks: String? = nil
    var hint = ""
    /// Large on the first screen, where a round plus stands beside the button.
    var lead = false
    var add: (() -> Void)? = nil
    let tap: () -> Void
    var body: some View {
        let f = item.face
        HStack(alignment: lead ? .bottom : .center, spacing: lead ? 8 : 14) {
            Button(action: tap) {
                VStack(alignment: .leading, spacing: lead ? 1 : 3) {
                    // On the first screen the line runs on over the buttons.
                    if lead {
                        Text(" ").studio(13, 500).frame(maxWidth: .infinity).overlay(alignment: .leading) { Text(asks ?? f.label).studio(13, 500).fixedSize() }
                            .foregroundStyle(theme.ink.opacity(0.92))
                    } else { Text(f.label).studio(13, 500).foregroundStyle(theme.ink.opacity(0.72)).lineLimit(1).minimumScaleFactor(0.75) }
                    if lead, let s = f.stamp {
                        HStack(spacing: 10) {
                            SessionStamp(stamp: s, size: .large, theme: theme)
                            LeadName(name: f.title).foregroundStyle(theme.ink)
                        }
                        .frame(height: 48).padding(.top, 4)
                    } else {
                        Text(f.title).studio(lead ? 40 : 30, 300, tracking: lead ? -1.8 : -1.2).foregroundStyle(theme.ink).lineLimit(1).minimumScaleFactor(0.55)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
            }
            .buttonStyle(.studio)
            .disabled(!f.opens && item.more.isEmpty)
            .accessibilityLabel(voice(asks, f.spoken)).accessibilityHint(hint)
            .accessibilityIdentifier("card-\(f.id)")
            if let add { AddRound(theme: theme, tap: add) }
            if let b = item.main { DayMain(button: b, theme: theme, tall: lead) }
        }
    }
}

/// A name beside its square: on one line where it fits, else smaller on two. Never cut short.
private struct LeadName: View {
    let name: String
    var body: some View {
        ViewThatFits(in: .horizontal) {
            Text(name).studio(28, 300, tracking: -1).lineLimit(1).fixedSize()
            Text(name).studio(21, 400, tracking: -0.5).lineSpacing(-2).lineLimit(2).minimumScaleFactor(0.6)
        }
    }
}

/// Start in the accent; Open, Swap and the like outlined.
private struct DayMain: View {
    let button: DayButton
    let theme: Theme
    var tall = false
    var body: some View {
        let main = button.look == .main
        Button(action: button.action) {
            Text(button.title.uppercased()).studio(12, 500, tracking: 1.2).fixedSize()
                .foregroundStyle(main ? Theme.onAcid : theme.ink)
                .padding(.horizontal, main ? 27 : 20).frame(height: main || tall ? 48 : 42)
                .background { if main { Capsule().fill(Theme.acid) } else { Capsule().strokeBorder(theme.ink.opacity(0.45), lineWidth: 1) } }
                .tapArea(main ? 0 : 1)
        }
        .buttonStyle(.studioPill)
        .accessibilityLabel(button.spoken)
        .accessibilityIdentifier(main ? "front-start" : "")
    }
}

/// The round plus beside the session's button: everything that can be added or changed (AddSheet).
struct AddRound: View {
    @Environment(AppModel.self) private var app
    let theme: Theme
    let tap: () -> Void
    var body: some View {
        Button { Haptics.play(.tap); tap() } label: {
            Path { p in p.move(to: CGPoint(x: 8, y: 0)); p.addLine(to: CGPoint(x: 8, y: 16)); p.move(to: CGPoint(x: 0, y: 8)); p.addLine(to: CGPoint(x: 16, y: 8)) }
                .stroke(theme.ink, style: StrokeStyle(lineWidth: 1.5, lineCap: .round)).frame(width: 16, height: 16)
                .frame(width: 48, height: 48)
                .overlay { Circle().strokeBorder(theme.ink.opacity(0.6), lineWidth: 1.2) }
                .contentShape(Circle())
        }
        .buttonStyle(.studioPill)
        .accessibilityLabel("Add or change").accessibilityIdentifier("train-add")
        .tourSpot(.plus, app)
    }
}

/// What is in the first screen's session, opened under its name: the first three lifts, the rest a tap away.
struct LeadMore: View {
    @Environment(AppModel.self) private var app
    let item: DayItem
    let theme: Theme
    @State private var all = ["trainback", "trainbackmore", "trainwhy", "weekdone"].contains(MotionShots.screen ?? "")
    var body: some View {
        let f = item.face, left = f.lines.count - 3
        VStack(alignment: .leading, spacing: 0) {
            if left > 1, !all {
                CardLines(face: f, words: theme.ink, planned: nil, limit: 3).foregroundStyle(theme.ink)
                HStack(spacing: 20) {
                    word("\(left) more", quiet: true) { withAnimation(Motion.collapse.calm) { all = true } }
                        .accessibilityLabel("\(left) more lifts").accessibilityIdentifier("lead-all")
                    Spacer(minLength: 0)
                    if f.edits { word("Add a lift") { app.trainSheet = .cardAdd } }
                    if let c = item.more.first(where: { $0.title == "Change" }) { word("Change", c.action).accessibilityLabel(c.spoken) }
                }
                .frame(minHeight: 48)
            } else { DayMore(item: item, theme: theme) }
        }
        // One added is there to see.
        .onChange(of: f.lines.count) { all = true }
    }
    private func word(_ s: String, quiet: Bool = false, _ tap: @escaping () -> Void) -> some View {
        Button { Haptics.play(.tap); tap() } label: {
            Text(s).studio(14, 500).foregroundStyle(theme.ink.opacity(quiet ? 0.72 : 1)).fixedSize().frame(minHeight: 44).contentShape(Rectangle())
        }
        .buttonStyle(.studio)
    }
}

/// The smaller buttons, then what is in the session.
struct DayMore: View {
    let item: DayItem
    let theme: Theme
    var lines = true
    var body: some View {
        let f = item.face
        VStack(alignment: .leading, spacing: 0) {
            if f.setsTotal > 0 { ticks.padding(.bottom, 16) }
            if !item.more.isEmpty {
                ChipFlow(spacing: 8) {
                    ForEach(item.more, id: \.title) { b in CardPill(title: b.title, spoken: b.spoken, theme: theme, action: b.action) }
                }
                .padding(.bottom, 14)
            }
            if lines, f.opens { CardLines(face: f, words: theme.ink, planned: item.planned).foregroundStyle(theme.ink) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
    /// A tick a set, solid once done.
    private var ticks: some View {
        HStack(spacing: item.face.setsTotal > 16 ? 2 : 4) {
            ForEach(0..<item.face.setsTotal, id: \.self) { i in
                Capsule().fill(theme.ink.opacity(i < item.face.setsDone ? 1 : 0.2)).frame(height: 3)
            }
        }
        .still()
    }
}

struct CardPill: View {
    let title: String
    var spoken: String? = nil
    let theme: Theme
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Text(title.uppercased()).studio(11, 500, tracking: 0.6).lineLimit(1).foregroundStyle(theme.ink)
                .padding(.horizontal, 16).lineBox(36)
                .overlay { Capsule().strokeBorder(theme.ink.opacity(0.45), lineWidth: 1) }
                .tapArea(4)
        }
        .buttonStyle(.studio)
        .accessibilityLabel(spoken ?? title)
    }
}

extension View {
    /// Drawn, not touched or read.
    func still() -> some View { allowsHitTesting(false).accessibilityHidden(true) }
}

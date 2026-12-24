import SwiftUI
import AppCore

/* The back of a session card: what is in it, each with its sets, reps and today's weight; or, once it is
   done, what you logged and how it compares with the last time (its row opens How to).
   A lift's row opens to where its weight came from, Swap, its number of sets, How to and Remove
   (AppCore CardEdit). A tap anywhere else turns the card back. */
struct PlanCardBack<Extra: View>: View {
    @Environment(AppModel.self) private var app
    @Environment(\.accessibilityReduceMotion) private var reduce
    let face: PlanCardFace
    let theme: Theme
    let lit: Bool
    let contours: Bool
    let turn: () -> Void
    let act: () -> Void
    /// Under the list (Cardio's machines).
    @ViewBuilder let extra: () -> Extra
    /// The lift being changed, by its place.
    @State private var open: Int?

    var body: some View {
        let c = theme.planCard(lit: lit)
        ZStack(alignment: .topLeading) {
            Button(action: turn) {
                ZStack {
                    c.ground
                    if contours { CardContours().stroke(c.words, style: StrokeStyle(lineWidth: 1.6, lineCap: .round, lineJoin: .round)).opacity(0.12) }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.studio)
            .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 0) {
                head
                ScrollViewReader { scroll in
                    ScrollView {
                        VStack(alignment: .leading, spacing: 0) {
                            ForEach(Array(face.lines.enumerated()), id: \.offset) { i, l in
                                VStack(alignment: .leading, spacing: 0) {
                                    Rectangle().fill(c.words.opacity(0.25)).frame(height: 1)
                                    if face.lifts { lift(i, l) } else { plain(l) }
                                }
                                .id(i)
                            }
                            extra().padding(.top, 14)
                        }
                        .contentShape(Rectangle()).onTapGesture(perform: turn).fadeContent()
                    }
                    .scrollIndicators(.hidden).scrollBounceBehavior(.basedOnSize).fadesMore()
                    // A lift just added, or a row just opened, comes to the middle, clear of both fades.
                    .onChange(of: face.lines.count) { was, now in if now > was, MotionShots.screen != "trainbackmore" { show(now - 1, scroll) } }
                    .onChange(of: open) { if let i = open { show(i, scroll) } }
                }
                HStack {
                    CardButton(title: face.action, spoken: voice(face.action, face.title), ink: lit ? theme.lit.button : c.words, ground: lit ? theme.lit.onButton : c.ground, act: act)
                    Spacer(minLength: 8)
                    if !face.backNote.isEmpty { Text(face.backNote.uppercased()).studio(11, 500, tracking: 0.6).opacity(0.72) }
                    if face.edits { word("Add a lift", underline: true) { app.trainSheet = .cardAdd } }
                }
                .frame(height: 34).padding(.top, 10)
            }
            .padding(.horizontal, 18).padding(.bottom, 18)
        }
        .foregroundStyle(c.words)
        .frame(width: PlanCardFace.size.width, height: PlanCardFace.size.height)
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .onAppear { if MotionShots.screen == "trainwhy" { open = 0 } }
        .onChange(of: face.lines.map(\.name)) { open = nil }
    }

    private func show(_ i: Int, _ scroll: ScrollViewProxy) {
        withAnimation(reduce ? nil : .easeInOut(duration: 0.3)) { scroll.scrollTo(i, anchor: .center) }
    }

    private var head: some View {
        HStack {
            Text(face.title.uppercased()).studio(11, 500, tracking: 0.6).lineLimit(1).accessibilityAddTraits(.isHeader)
            Spacer(minLength: 8)
            word("Back", underline: true, turn).accessibilityLabel("Turn the card back")
        }
        .frame(height: 48)
    }

    /// Small capitals that do something, 44 pt tall to the finger.
    private func word(_ s: String, underline: Bool = false, _ tap: @escaping () -> Void) -> some View {
        Button(action: tap) {
            Text(s.uppercased()).studio(11, 500, tracking: 0.6).underline(underline).fixedSize()
                .padding(.vertical, 15).padding(.horizontal, 4).contentShape(Rectangle()).padding(.vertical, -15).padding(.horizontal, -4)
        }
        .buttonStyle(.studio)
        .accessibilityLabel(s)
    }

    /// A run's or a stretch session's line.
    private func plain(_ l: TodayCard.Line) -> some View {
        HStack(spacing: 10) {
            Text(l.name).studio(14, 500).lineLimit(1).truncationMode(.tail)
            Spacer(minLength: 4)
            Text(app.units.dose(l.dose)).studio(14, 500).opacity(0.72).fixedSize()
        }
        .frame(height: 40).accessibilityElement(children: .combine)
    }

    @ViewBuilder private func lift(_ i: Int, _ l: TodayCard.Line) -> some View {
        let on = open == i
        Button {
            Haptics.play(.tap)
            // A session already saved has nothing to change: How to.
            guard face.edits else { app.sheet = .howTo(l.name); return }
            withAnimation(reduce ? nil : .easeInOut(duration: 0.25)) { open = on ? nil : i }
        } label: {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(l.name).studio(14, 500).lineLimit(1).truncationMode(.tail)
                    Text(said(l)).studio(12, 500).opacity(0.72).lineLimit(1).minimumScaleFactor(0.8)
                }
                Spacer(minLength: 4)
                Text(face.edits ? (on ? "CLOSE" : "EDIT") : l.vs?.uppercased() ?? "HOW TO").studio(11, 500, tracking: 0.6).opacity(0.72).fixedSize()
            }
            .frame(height: 48).contentShape(Rectangle())
        }
        .buttonStyle(.studio)
        .accessibilityLabel(voice(l.name, said(l), l.vs))
        .accessibilityHint(!face.edits ? "Opens how to do it" : on ? "Closes it" : "Swap it, change its sets or take it out")
        .accessibilityIdentifier("back-lift-\(i)")
        if on {
            VStack(alignment: .leading, spacing: 0) {
                // Where today's weight came from (AppCore WhyLine).
                if let w = l.why {
                    Text("Why: " + w).studio(12, 500).opacity(0.72).lineLimit(2).fixedSize(horizontal: false, vertical: true).padding(.bottom, 4)
                }
                HStack(spacing: 0) {
                    word("Swap") { app.trainSheet = .cardSwap(i, l.name) }.accessibilityLabel("Swap \(l.name)")
                    Spacer(minLength: 6)
                    if l.sets > 0 { sets(i, l); Spacer(minLength: 6) }
                    word("How to") { app.sheet = .howTo(l.name) }.accessibilityLabel("How to for \(l.name)")
                    if face.lines.count > 1 {
                        Spacer(minLength: 6)
                        word("Remove") { app.editCard(.remove, lift: i, name: l.name) }.accessibilityLabel("Remove \(l.name)")
                    }
                }
                .frame(height: 44)
            }
            // A miss between the words does not turn the card.
            .contentShape(Rectangle()).onTapGesture {}
            .transition(.opacity)
        }
    }

    private func said(_ l: TodayCard.Line) -> String {
        let parts: [String?] = [app.units.dose(l.dose), l.weight, l.done > 0 ? "\(l.done) done" : nil]
        return parts.compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " \u{00B7} ")
    }

    /// − 4 sets +
    private func sets(_ i: Int, _ l: TodayCard.Line) -> some View {
        let n = l.sets
        return HStack(spacing: 0) {
            step("\u{2212}", "One set less of \(l.name)") { app.editCard(.fewerSets, lift: i, name: l.name) }.opacity(n > max(1, l.done) ? 1 : 0.3).disabled(n <= max(1, l.done))
            Text(n == 1 ? "1 SET" : "\(n) SETS").studio(11, 500, tracking: 0.6).fixedSize().accessibilityLabel("\(n) set\(n == 1 ? "" : "s")")
            step("+", "One set more of \(l.name)") { app.editCard(.moreSets, lift: i, name: l.name) }.opacity(n < 10 ? 1 : 0.3).disabled(n >= 10)
        }
    }
    private func step(_ s: String, _ spoken: String, _ tap: @escaping () -> Void) -> some View {
        Button(action: tap) { Text(s).studio(18, 400).frame(width: 30, height: 44).contentShape(Rectangle()) }
            .buttonStyle(.studio).accessibilityLabel(spoken)
    }
}

/// The list behind the card's Swap and Add a lift: the log sheet's own, without what is in the session.
struct CardLiftSheet: View {
    @Environment(AppModel.self) private var app
    /// The lift being swapped, or nil to add one.
    let swap: (lift: Int, name: String)?
    let close: () -> Void

    var body: some View {
        let s = LogSheet(app.liftToday)
        let here: Set<String> = Set(s.lifts.map { $0.name.lowercased() })
        let all: [PickListSheet.Item] = s.liftNames.filter { !here.contains($0.lowercased()) }.map { .init(id: $0, title: $0, sub: "") }
        if let w = swap {
            let a = s.alternatives(lift: w.lift, limit: 60)
            let near: [PickListSheet.Item] = a.list.filter { !here.contains($0.name.lowercased()) }.map { .init(id: $0.id, title: $0.name, sub: $0.sub) }
            let names: Set<String> = Set(near.map(\.title))
            PickListSheet(title: "Swap exercise", lead: a.lead, items: near.isEmpty ? all : near, search: true,
                          pick: { it in close(); app.editCard(.swap(to: it.title), lift: w.lift, name: w.name) }, close: close,
                          pinnable: !near.isEmpty, using: true, more: near.isEmpty ? [] : all.filter { !names.contains($0.title) })
        } else {
            PickListSheet(title: "Add a lift", lead: nil, items: all, search: true,
                          pick: { it in close(); app.editCard(.add(it.title)) }, close: close)
        }
    }
}

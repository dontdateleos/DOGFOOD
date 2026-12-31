import SwiftUI
import AppCore

/* What is in an open session card: each lift with its sets, reps and today's weight; or, once it is
   done, what you logged and how it compares with the last time (its row opens How to).
   A lift's row opens to where its weight came from, Swap, its number of sets, How to and Remove
   (AppCore CardEdit). */
struct CardLines: View {
    @Environment(AppModel.self) private var app
    @Environment(\.accessibilityReduceMotion) private var reduce
    @Environment(\.dynamicTypeSize) private var textSize
    let face: DayFace
    let words: Color
    let planned: (() -> Void)?
    /// Only the first so many, without the foot (LeadMore has its own).
    var limit: Int? = nil
    /// The lift being changed, by its place.
    @State private var open: Int? = MotionShots.screen == "trainwhy" ? 0 : nil

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if !face.said.isEmpty {
                Text("Your coach: " + face.said).studio(13, 500).fixedSize(horizontal: false, vertical: true).padding(.bottom, 12).allowsHitTesting(false)
            }
            ForEach(Array(face.lines.prefix(limit ?? .max).enumerated()), id: \.offset) { i, l in
                Rectangle().fill(words.opacity(0.25)).frame(height: 1).still()
                if face.lifts { lift(i, l) } else { plain(l) }
            }
            if limit != nil { Rectangle().fill(words.opacity(0.25)).frame(height: 1).still() }
            else if face.edits || planned != nil || !face.note.isEmpty {
                Rectangle().fill(words.opacity(0.25)).frame(height: 1).still()
                HStack {
                    if face.edits { word("Add a lift", underline: true) { app.trainSheet = .cardAdd } }
                    Spacer(minLength: 8)
                    if let planned { word("Log as planned", underline: true, planned) }
                    if !face.note.isEmpty { Text(face.note.uppercased()).studio(11, 500, tracking: 0.6).opacity(0.72) }
                }
                .frame(minHeight: 44)
            }
        }
        .onChange(of: face.lines.map(\.name)) { open = nil }
    }

    /// Small capitals that do something, 44 pt tall to the finger.
    private func word(_ s: String, underline: Bool = false, _ tap: @escaping () -> Void) -> some View {
        Button(action: tap) {
            Text(s.uppercased()).studio(11, 500, tracking: 0.6).underline(underline).fixedSize()
                .frame(minHeight: 44).padding(.horizontal, 4).contentShape(Rectangle()).padding(.horizontal, -4)
        }
        .buttonStyle(.studio)
        .accessibilityLabel(s)
    }

    /// A run's or a stretch session's line.
    private func plain(_ l: TodayCard.Line) -> some View {
        HStack(spacing: 10) {
            Text(l.name).studio(14, 500).lineLimit(textSize.isAccessibilitySize ? 3 : 1).truncationMode(.tail)
            Spacer(minLength: 4)
            Text(app.units.dose(l.dose)).studio(14, 500).opacity(0.72).fixedSize()
        }
        .frame(minHeight: 40).allowsHitTesting(false).accessibilityElement(children: .combine)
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
                    Text(l.name).studio(14, 500).lineLimit(textSize.isAccessibilitySize ? 3 : 1).truncationMode(.tail)
                    Text(said(l)).studio(12, 500).opacity(0.72).lineLimit(1).minimumScaleFactor(0.8)
                }
                Spacer(minLength: 4)
                Text(face.edits ? (on ? "CLOSE" : "EDIT") : l.vs?.uppercased() ?? "HOW TO").studio(11, 500, tracking: 0.6).opacity(0.72).fixedSize()
            }
            .padding(.vertical, 5).frame(minHeight: 48).contentShape(Rectangle())
        }
        .buttonStyle(.studio)
        .accessibilityLabel(voice(l.name, said(l), l.vs))
        .accessibilityHint(!face.edits ? "Opens how to do it" : on ? "Closes it" : "Swap it, change its sets or take it out")
        .accessibilityIdentifier("back-lift-\(i)")
        if on {
            VStack(alignment: .leading, spacing: 0) {
                // Where today's weight came from (AppCore WhyLine).
                if let w = l.why {
                    Text("Why: " + w).studio(12, 500).opacity(0.72).lineLimit(5).fixedSize(horizontal: false, vertical: true).padding(.bottom, 4)
                }
                let row = textSize.isAccessibilitySize ? AnyLayout(ChipFlow(spacing: 16)) : AnyLayout(HStackLayout(spacing: 16))
                row {
                    word("Swap") { app.trainSheet = .cardSwap(i, l.name) }.accessibilityLabel("Swap \(l.name)")
                    if l.sets > 0 { sets(i, l) }
                    word("How to") { app.sheet = .howTo(l.name) }.accessibilityLabel("How to for \(l.name)")
                    if face.lines.count > 1 {
                        word("Remove") { app.editCard(.remove, lift: i, name: l.name) }.accessibilityLabel("Remove \(l.name)")
                    }
                }
                .frame(minHeight: 44)
            }
            // A miss between the words does not close the card.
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

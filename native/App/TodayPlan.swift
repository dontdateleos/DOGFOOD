import SwiftUI
import AppCore

/* Train › Today, straight on the page: Strength, Cardio and Mobility as underlined words, then the
   chosen one's name and its lifts between hairlines, as the other tabs set their pages. A swipe or
   a tap on a word changes kind; the button on the colour above starts it; a lift opens How to.
   The largest text sizes keep the pills and the plain list (TrainView). */
struct TodayPlan<Machines: View>: View {
    @Environment(AppModel.self) private var app
    @Environment(\.tabPeek) private var peek
    @Environment(\.accessibilityReduceMotion) private var reduce
    /// One per kind, in the order the words are read.
    let plans: [TodayCard]
    /// The kind on the colour above (Today.sessionType).
    let type: String
    let theme: Theme
    /// What follows starts with a hairline of its own, which closes the list.
    var open = false
    /// Under Cardio: the run and the machines.
    @ViewBuilder let machines: () -> Machines
    @State private var at: String?
    @State private var place: CGRect = .zero
    /// How tall each kind's page is: the row is as tall as the one shown, not the tallest.
    @State private var heights: [String: CGFloat] = [:]

    private var kind: String { at ?? TodayCard.kind(type) }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            words.padding(.horizontal, gutter)
            ScrollView(.horizontal) {
                HStack(alignment: .top, spacing: 0) {
                    ForEach(plans, id: \.kind) { p in
                        page(p).padding(.horizontal, gutter).containerRelativeFrame(.horizontal, alignment: .topLeading)
                            .fixedSize(horizontal: false, vertical: true)
                            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { heights[p.kind] = $0 }
                            .accessibilityHidden(p.kind != kind)
                    }
                }
                .scrollTargetLayout()
                .frame(height: heights[kind], alignment: .top)
            }
            .frame(height: heights[kind], alignment: .top)
            .animation(reduce ? nil : .easeInOut(duration: 0.3), value: kind)
            .scrollTargetBehavior(.paging)
            .scrollPosition(id: $at, anchor: .leading)
            .scrollIndicators(.hidden)
        }
        // The tab swipe keeps off the plan until the last kind, where it carries on to the next tab.
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { place = $0; claim() }
        .onChange(of: peek) { if peek { app.todaySwipe = nil } else { claim() } }
        // Set once the pages are there: a place given before they are laid out is not scrolled to.
        .onAppear { if at == nil { at = TodayCard.kind(type) } }
        .onChange(of: at) { was, _ in claim(); if was != nil { front() } }
        .onChange(of: type) { let k = TodayCard.kind(type); if at != k { at = k } }
        .onDisappear { if !peek { app.todaySwipe = nil } }
    }

    private func claim() {
        if !peek { app.todaySwipe = at == plans.last?.kind ? nil : place }
    }

    /// What a kind logs as: Cardio is the run unless another machine is what today holds.
    private func logType(_ kind: String) -> String {
        kind == "run" ? Cardio.pillType(app.records, today: app.day.today) : kind
    }

    /// The kind on the page is the session on the colour.
    private func front() {
        guard !peek, let k = at, k != TodayCard.kind(type) else { return }
        app.trainType = logType(k)
        Haptics.play(.tick)
    }

    /// The three words, the chosen one underlined; how long it takes, or where it stands, at the right.
    private var words: some View {
        HStack(alignment: .top, spacing: 18) {
            ForEach(plans, id: \.kind) { p in
                let on = p.kind == kind
                Button { withAnimation(reduce ? nil : .easeInOut(duration: 0.3)) { at = p.kind } } label: {
                    Text(p.word).studio(14, 500).fixedSize().opacity(on ? 1 : 0.6)
                        .padding(.bottom, 5)
                        .overlay(alignment: .bottom) { if on { Rectangle().fill(theme.ink).frame(height: 1.5) } }
                        .padding(.vertical, 11)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.studio)
                .accessibilityAddTraits(on ? .isSelected : [])
                .accessibilityIdentifier("today-\(p.kind)")
            }
            Spacer(minLength: 4)
            if let p = plans.first(where: { $0.kind == kind }) {
                Text(p.left.isEmpty ? p.status : p.left).studio(14, 500).lineLimit(1).minimumScaleFactor(0.8).padding(.vertical, 11)
            }
        }
        .foregroundStyle(theme.ink)
        .padding(.vertical, -11)
    }

    private func page(_ p: TodayCard) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(p.title).studio(46, 300, tracking: -2.2).lineLimit(1).minimumScaleFactor(0.6).padding(.leading, -2)
                .padding(.top, 18).padding(.bottom, 12)
                .accessibilityAddTraits(.isHeader)
            if !p.lines.isEmpty {
                ForEach(Array(p.lines.enumerated()), id: \.offset) { _, l in
                    Rule(theme: theme)
                    if p.kind == "strength", !Self.isMore(l) {
                        Button { app.sheet = .howTo(l.name) } label: { row(l) }
                            .buttonStyle(.studio)
                            .accessibilityLabel(voice(l.name, l.dose, l.weight, l.why)).accessibilityHint("Opens how to do it")
                    } else { row(l).accessibilityElement(children: .combine) }
                }
                if !open || p.kind == "run" { Rule(theme: theme) }
            }
            if p.kind == "run" { machines().padding(.top, p.lines.isEmpty ? 4 : 16) }
        }
        .foregroundStyle(theme.ink)
    }

    /// "2 more": a count, not a lift.
    private static func isMore(_ l: TodayCard.Line) -> Bool { l.dose.isEmpty && l.name.hasSuffix(" more") }

    private func row(_ l: TodayCard.Line) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 10) {
                Text(l.name).studio(15, 500).lineLimit(1).truncationMode(.tail)
                Spacer(minLength: 4)
                Text(doseWords(l)).studio(15, 500).fixedSize()
            }
            // Where today's weight came from (AppCore WhyLine).
            if let w = l.why {
                Text("Why: " + w).studio(13, 500).opacity(0.6).lineLimit(2).minimumScaleFactor(0.9)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.vertical, l.why == nil ? 0 : 11)
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading).contentShape(Rectangle())
    }

    /// "3 × 5 · 85 kg": the sets and reps, then today's weight.
    private func doseWords(_ l: TodayCard.Line) -> String {
        let dose: String = app.units.dose(l.dose)
        guard let w = l.weight else { return dose }
        return dose.isEmpty ? w : dose + " \u{00B7} " + w
    }
}

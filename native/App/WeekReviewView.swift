import SwiftUI
import AppCore

/* WEEK IN REVIEW (#s2review in the Studio look): the verdict strip, the week in big thin figures,
   the bests as hairline rows, what next week is for, Done (or Plan next week) and Share. Over the
   whole screen with Train's colour fading in from the top. Opened by the week's count on Train ›
   Week and by dogfood://review (the Sunday reminder). Every planned session done rains confetti,
   once a week. AppCore ReviewPage has the facts. */
struct WeekReviewView: View {
    @Environment(AppModel.self) private var app
    let topInset: CGFloat

    var body: some View {
        let theme = app.theme
        let m = app.model("review") { ReviewPage(day: $0.day, records: $0.records, content: $0.content) }
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                VStack(alignment: .leading, spacing: 0) {
                    BigPageTop(theme: theme.on(.train)) { close() }
                    BigPageTitle(theme: theme.on(.train), title: "Week in review", subtitle: m.range).rise(0)
                }
                .bandTop(theme.band(.train), paper: theme.paper, inset: topInset)
                strip(m, theme).padding(.top, 46).rise(1)
                if m.band != "quiet" {
                    tiles(m, theme).padding(.top, 10).rise(2)
                    section("Bests", theme) {
                        if m.bests.isEmpty {
                            Text(m.noBests).studio(15, 400).foregroundStyle(theme.ink).padding(.top, 6)
                        } else {
                            ForEach(Array(m.bests.enumerated()), id: \.offset) { i, b in
                                VStack(alignment: .leading, spacing: 3) {
                                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                                        Text(b.name).studio(17, 400, tracking: -0.17).lineLimit(1)
                                        Spacer(minLength: 0)
                                        Text(b.weight).monospacedDigit().studio(17, 400, tracking: -0.17)
                                    }
                                    Text(b.kind.uppercased()).micro().foregroundStyle(theme.ink)
                                }
                                .foregroundStyle(theme.ink)
                                .padding(.vertical, 12)
                                .overlay(alignment: .top) { if i > 0 { Rule(theme: theme) } }
                            }
                            if m.moreBests > 0 {
                                Text("+\(m.moreBests) more").studio(15, 400).foregroundStyle(theme.ink)
                            }
                        }
                    }
                    .rise(3)
                }
                if let n = m.next {
                    section(n.label, theme) {
                        if !n.title.isEmpty { Text(n.title).studio(28, 300, tracking: -0.84).foregroundStyle(theme.ink).padding(.top, 8) }
                        if !n.sub.isEmpty { Text(n.sub).studio(15, 400).foregroundStyle(theme.ink).fixedSize(horizontal: false, vertical: true).padding(.top, 6) }
                        if n.planned > 0 { Text("\(n.planned) session\(n.planned == 1 ? "" : "s") planned").studio(15, 400).foregroundStyle(theme.ink).padding(.top, 6) }
                    }
                    .rise(4)
                }
                buttons(m, theme).padding(.top, 12).padding(.horizontal, gutter).rise(5)
                Spacer(minLength: 60)
            }
            .padding(.top, topInset)
        }
        .overlay(alignment: .top) { StatusBarStrip(color: theme.band(.train), height: topInset) }
        .scrollIndicators(.hidden)
        .ignoresSafeArea(edges: .top)
        .background(theme.paper)
        #if DEBUG
        // -PMScreen sharecard: the week's share card, as Share draws it.
        .overlay { if UserDefaults.standard.string(forKey: "PMScreen") == "sharecard" { ShareCardPreview(card: .week(m)) } }
        #endif
        .onAppear {
            // Every planned session done: confetti, once a week (the save's own celebration counts).
            let old: String = Celebration.storageKey("week-all-done:\(m.start)")
            if m.allDone && !MotionShots.still && app.records[old] == nil { app.celebrateOnce(Celebration.weekKey(monday: m.start)) }
        }
    }

    private func close() { app.reviewOpen = false }

    // MARK: parts

    private func strip(_ m: ReviewPage, _ theme: Theme) -> some View {
        HStack(spacing: 14) {
            ZStack {
                if m.allDone {
                    Circle().fill(Tab.train.pop)
                    TickMark().stroke(Tab.train.onPop, style: StrokeStyle(lineWidth: 2.6, lineCap: .round, lineJoin: .round)).frame(width: 24, height: 24)
                } else {
                    Circle().strokeBorder(theme.paper, lineWidth: 1)
                    Flame().stroke(theme.paper, style: StrokeStyle(lineWidth: 2.2, lineCap: .round, lineJoin: .round)).frame(width: 24, height: 24)
                }
            }
            .frame(width: 44, height: 44)
            VStack(alignment: .leading, spacing: 2) {
                Text(m.headline).studio(26, 300, tracking: -0.78)
                Text(m.line).studio(14, 400).opacity(0.8).fixedSize(horizontal: false, vertical: true)
            }
            .foregroundStyle(theme.paper)
            Spacer(minLength: 0)
        }
        .padding(.vertical, 16).padding(.horizontal, 18)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(theme.ink))
        .padding(.horizontal, gutter)
    }

    /// A tile as one VoiceOver element: "4 sessions, Trained".
    static func tileSpoken(_ big: String, _ unit: String, _ label: String) -> String {
        let figure: String = unit.isEmpty ? big : big + " " + unit
        return figure + ", " + label
    }

    private func tiles(_ m: ReviewPage, _ theme: Theme) -> some View {
        let t = m.tiles
        return LazyVGrid(columns: [GridItem(.flexible(), spacing: 22), GridItem(.flexible())], alignment: .leading, spacing: 0) {
            ForEach(t.indices, id: \.self) { i in
                VStack(alignment: .leading, spacing: 0) {
                    HStack(alignment: .lastTextBaseline, spacing: 3) {
                        CountUp(text: t[i].big) { Text($0).studio(40, 200, tracking: -2) }
                        if !t[i].unit.isEmpty { Text(t[i].unit).studio(13, 400).foregroundStyle(theme.ink) }
                    }
                    .frame(height: 40)
                    Text(t[i].label.uppercased()).micro().padding(.top, 7)
                }
                .foregroundStyle(theme.ink)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Self.tileSpoken(t[i].big, t[i].unit, t[i].label))
                .padding(.top, 14).padding(.bottom, 12)
                .overlay(alignment: .top) { Rectangle().fill(theme.ink.opacity(0.34)).frame(height: 1) }
            }
        }
        .padding(.horizontal, gutter)
    }

    private func section<C: View>(_ label: String, _ theme: Theme, @ViewBuilder _ c: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(label.uppercased()).micro().foregroundStyle(theme.ink)
            c()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 14)
        .overlay(alignment: .top) { Rectangle().fill(theme.ink.opacity(0.34)).frame(height: 1) }
        .padding(.top, 12)
        .padding(.horizontal, gutter)
    }

    private func buttons(_ m: ReviewPage, _ theme: Theme) -> some View {
        VStack(spacing: 10) {
            Button {
                close()
                if m.plansNext { app.switchTab(.build); app.buildPage = .program }
            } label: {
                Text(m.plansNext ? "PLAN NEXT WEEK" : "DONE").kicker().foregroundStyle(theme.paper)
                    .frame(maxWidth: .infinity).frame(height: 54)
                    .background(Capsule().fill(theme.ink))
            }
            .buttonStyle(.studioPill)
            if m.sessions > 0 {
                // The card as a picture (stShareCard), through the share sheet.
                ShareLink(item: ShareCardItem(card: .week(m), app: app), preview: SharePreview("Week of " + m.startLabel)) {
                    Text("SHARE THIS WEEK").kicker().foregroundStyle(theme.ink)
                        .frame(maxWidth: .infinity).frame(height: 46)
                        .overlay(Capsule().strokeBorder(theme.ink, lineWidth: 1))
                        .contentShape(Capsule())
                }
                .buttonStyle(.studioPill)
            }
        }
    }
}

/// The strip's flame (the old app's icon, in its 24 x 24 box).
private struct Flame: Shape {
    func path(in r: CGRect) -> Path {
        let s = r.width / 24
        func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: r.minX + x * s, y: r.minY + y * s) }
        var p = Path()
        p.move(to: pt(12, 3))
        p.addCurve(to: pt(17, 13), control1: pt(13, 6), control2: pt(17, 8))
        p.addCurve(to: pt(12, 18), control1: pt(17, 15.76), control2: pt(14.76, 18))
        p.addCurve(to: pt(7, 13), control1: pt(9.24, 18), control2: pt(7, 15.76))
        p.addCurve(to: pt(9, 9), control1: pt(7, 11), control2: pt(8, 10))
        p.addCurve(to: pt(11, 12), control1: pt(9, 11), control2: pt(10, 12))
        p.addCurve(to: pt(12, 3), control1: pt(11, 9), control2: pt(10, 6))
        p.closeSubpath()
        return p
    }
}

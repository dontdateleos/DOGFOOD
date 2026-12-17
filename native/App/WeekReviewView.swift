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
        let m = ReviewPage(day: app.day, records: app.records, content: app.content)
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                ZStack(alignment: .topLeading) {
                    Button { close() } label: {
                        Circle().strokeBorder(theme.ink.opacity(0.34), lineWidth: 1).frame(width: 46, height: 46)
                            .overlay(BackChevron().stroke(theme.ink, style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round)).frame(width: 20, height: 20))
                            .contentShape(Circle())
                    }
                    .buttonStyle(.studio).offset(x: 14, y: 12)
                    .accessibilityLabel("Back")
                    VStack(alignment: .leading, spacing: 0) {
                        Text("Week in").studio(46, 500, tracking: -2.3).frame(height: 45)
                        Text("review").studio(46, 500, tracking: -2.3).frame(height: 45)
                    }
                    .foregroundStyle(theme.ink).offset(x: 20, y: 64)
                }
                .frame(width: 390, height: 190, alignment: .topLeading)
                Text(m.range.uppercased()).studio(11, 500, tracking: 0.99).foregroundStyle(theme.ink)
                    .padding(.top, 6).padding(.horizontal, gutter).rise(0)
                strip(m, theme).padding(.top, 10).rise(1)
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
                                    Text(b.kind.uppercased()).studio(10, 500, tracking: 0.9).foregroundStyle(theme.ink)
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
        .scrollIndicators(.hidden)
        .ignoresSafeArea(edges: .top)
        .background(alignment: .top) {
            // --tb at 62% in White; Black's darkened band at full.
            let band = theme.band(.train), top = theme.mode == .white ? 0.62 : 1.0
            LinearGradient(colors: [band.opacity(top), band.opacity(0)], startPoint: .top, endPoint: .bottom)
                .frame(height: 280 + topInset)
                .ignoresSafeArea(edges: .top)
        }
        .background(theme.paper)
        .onAppear {
            // Every planned session done: confetti, once a week.
            if m.allDone && !MotionShots.still { app.celebrateOnce("week-all-done:\(m.start)") }
        }
    }

    private func close() { app.reviewOpen = false }

    // MARK: parts

    private func strip(_ m: ReviewPage, _ theme: Theme) -> some View {
        HStack(spacing: 14) {
            ZStack {
                if m.allDone {
                    Circle().fill(Color(hex: 0x1F9D5C))
                    TickMark().stroke(.white, style: StrokeStyle(lineWidth: 2.6, lineCap: .round, lineJoin: .round)).frame(width: 24, height: 24)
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
        .background(theme.ink)
        .padding(.horizontal, gutter)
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
                    Text(t[i].label.uppercased()).studio(10, 500, tracking: 0.9).padding(.top, 7)
                }
                .foregroundStyle(theme.ink)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, 14).padding(.bottom, 12)
                .overlay(alignment: .top) { Rectangle().fill(theme.ink.opacity(0.34)).frame(height: 1) }
            }
        }
        .padding(.horizontal, gutter)
    }

    private func section<C: View>(_ label: String, _ theme: Theme, @ViewBuilder _ c: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(label.uppercased()).studio(10, 500, tracking: 0.9).foregroundStyle(theme.ink)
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
                Text(m.plansNext ? "PLAN NEXT WEEK" : "DONE").studio(12, 500, tracking: 1.08).foregroundStyle(theme.paper)
                    .frame(maxWidth: .infinity).frame(height: 54)
                    .background(Capsule().fill(theme.ink))
            }
            .buttonStyle(.studioPill)
            if m.sessions > 0 {
                ShareLink(item: shareText(m)) {
                    Text("SHARE THIS WEEK").studio(12, 500, tracking: 1.08).foregroundStyle(theme.ink)
                        .frame(maxWidth: .infinity).frame(height: 46)
                        .overlay(Capsule().strokeBorder(theme.ink, lineWidth: 1))
                        .contentShape(Capsule())
                }
                .buttonStyle(.studioPill)
            }
        }
    }

    /// What Share sends: the week's count and its lines, as plain text.
    private func shareText(_ m: ReviewPage) -> String {
        let big = (m.planned > 0 ? "\(m.done) of \(m.planned)" : "\(m.sessions)") + " sessions"
        let lines = ["\(m.bestCount) \(m.bestCount == 1 ? "best" : "bests")", m.km > 0 ? "\(m.tiles.first { $0.unit == "km" }?.big ?? "") km run" : "",
                     m.tonnes > 0 ? "\(m.tiles.first { $0.unit == "t" }?.big ?? "") t lifted" : ""].filter { !$0.isEmpty }
        return "Week of \(m.range.components(separatedBy: " to ").first ?? "")\n\(big)\n" + lines.joined(separator: " \u{00B7} ")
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

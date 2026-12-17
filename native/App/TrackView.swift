import SwiftUI
import AppCore

/* Track: the old app's Data tab, Trends view, in its Studio look. A measure's latest figure on
   the band with how it moved on last week (swipe or tap a row to change it; the dots count the
   measures with data), its last 28 days as bars, then the rows: Recovery (Charge, Resting HR,
   Sleep, Sleep debt) and Body (Weight, Body fat) with a sparkline and the week's change, and
   Performance (Strength score, VO2 max, Running, the skills you chose, the mobility test), and
   the goals with a lift target. From AppCore's TrackScreen. History and Muscles are not built. */
struct TrackView: View {
    @Environment(AppModel.self) private var app
    let topInset: CGFloat
    @State private var chip = 0
    @State private var pick: TrackScreen.Metric = .charge

    var body: some View {
        let theme = app.theme
        let s = TrackScreen(day: app.day, records: app.records, content: app.content)
        GeometryReader { geo in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    TabHeader(theme: theme, tab: .track, dateLine: "")
                    chips(theme)
                    if chip == 0 {
                        if s.isEmpty {
                            VStack(alignment: .leading, spacing: 10) {
                                Text("TRENDS").studio(11, 500, tracking: 1.32)
                                Text("Nothing to show yet.").studio(40, 300, tracking: -1.2)
                                Text("Log a few mornings and sessions and your trends fill in.").studio(14, 500).opacity(0.88)
                            }
                            .foregroundStyle(theme.ink).padding(.horizontal, gutter).padding(.top, 60)
                        } else {
                            hero(s, theme)
                            groups(s, theme)
                        }
                    } else {
                        Text("\(chip == 1 ? "History" : "Muscles") is not in the Swift app yet.").studio(14, 500).foregroundStyle(theme.ink)
                            .padding(.horizontal, gutter).padding(.top, 80)
                    }
                    Spacer(minLength: 28)
                    Colophon(theme: theme).padding(.bottom, 80)
                }
                .frame(minHeight: geo.size.height - topInset, alignment: .top)
                .padding(.top, topInset)
                .background(alignment: .top) {
                    BandBackground(color: theme.band(.track), paper: theme.paper, solidEnd: topInset + 192, fadeEnd: topInset + 377)
                }
            }
            .scrollIndicators(.hidden)
        }
        .background(theme.paper)
    }

    private func chips(_ theme: Theme) -> some View {
        HStack(alignment: .top, spacing: 20) {
            ForEach(Array(["Trends", "History", "Muscles"].enumerated()), id: \.offset) { i, c in
                let on = i == chip
                let col = on && theme.mode == .black ? theme.accent(.track) : theme.ink
                Button { chip = i } label: {
                    VStack(alignment: .leading, spacing: 0) {
                        Text(c).studio(12, 500, tracking: 0.24).frame(height: 14.4).foregroundStyle(col).opacity(on ? 1 : 0.8)
                        Rectangle().fill(on ? col : .clear).frame(height: 2).padding(.top, 4)
                    }
                    .fixedSize()
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.leading, gutter).padding(.top, 14)
    }

    private func hero(_ s: TrackScreen, _ theme: Theme) -> some View {
        let h = s.hero(pick)
        let shown = s.shown(pick)
        return VStack(alignment: .leading, spacing: 0) {
            Text(h.kicker.uppercased()).studio(11, 500, tracking: 1.32).foregroundStyle(theme.ink)
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(h.figure).studio(h.large ? 97 : 106, 200, tracking: h.large ? -6.5 : -6).fixedSize()
                if let u = h.unit { Text(u).studio(24, 400) }
            }
            .frame(height: 80)
            .foregroundStyle(theme.mode == .black ? theme.accent(.track) : theme.ink)
            .padding(.leading, -5).padding(.top, 10)
            Text(h.caption).studio(14, 500).foregroundStyle(theme.ink.opacity(0.88)).fixedSize(horizontal: false, vertical: true).padding(.top, 12)
            if h.dots > 1 {
                HStack(spacing: 7) {
                    ForEach(0..<h.dots, id: \.self) { i in
                        Circle().fill(theme.ink).frame(width: 6.5, height: 6.5).opacity(i == h.dot ? 1 : 0.3)
                    }
                }
                .frame(maxWidth: .infinity).padding(.top, 15)
            }
            Text(h.label.uppercased()).studio(11, 500, tracking: 1.32).foregroundStyle(theme.ink.opacity(0.7)).padding(.top, 27)
            bars(h.bars, theme).padding(.top, 15.5)
        }
        .padding(.horizontal, gutter).padding(.top, 54)
        .contentShape(Rectangle())
        .gesture(DragGesture(minimumDistance: 30).onEnded { g in
            let all = s.withData
            guard let i = all.firstIndex(of: shown), abs(g.translation.width) > abs(g.translation.height) else { return }
            let j = g.translation.width < 0 ? min(all.count - 1, i + 1) : max(0, i - 1)
            pick = all[j]
        })
    }

    /// The last 28 readings: from 0 (or the lowest, if below), the last in the band's colour.
    private func bars(_ raw: [Double], _ theme: Theme) -> some View {
        let v = Array(raw.suffix(28))
        let lo = min(0, v.min() ?? 0), hi = max(lo + 1, v.max() ?? 1), H: CGFloat = 115
        return HStack(alignment: .bottom, spacing: 2.6) {
            ForEach(v.indices, id: \.self) { i in
                Rectangle().fill(i == v.count - 1 ? Tab.track.band : theme.ink)
                    .frame(height: max(3, CGFloat((v[i] - lo) / (hi - lo)) * H)).frame(maxWidth: .infinity)
            }
        }
        .frame(height: H, alignment: .bottom)
    }

    private func groups(_ s: TrackScreen, _ theme: Theme) -> some View {
        let rows = s.rows.filter { !$0.spark.isEmpty }
        let rec = rows.filter { ["charge", "restingHR", "sleepHrs", "sleepDebt"].contains($0.key) }
        let body = rows.filter { ["weight", "bodyFat"].contains($0.key) }
        var n = 0
        func next() -> String { n += 1; return String(format: "%02d", n) }
        let gs: [(String, String, [TrackScreen.Row])] = [("Recovery", rec), ("Body", body), ("Performance", s.performance)]
            .filter { !$0.1.isEmpty }.map { (next(), $0.0, $0.1) }
        let shown = s.shown(pick).rawValue
        return VStack(alignment: .leading, spacing: 0) {
            ForEach(gs, id: \.1) { g in
                HStack(spacing: 18) {
                    Text(g.0).studio(11, 500, tracking: 1.32).opacity(0.7)
                    Text(g.1.uppercased()).studio(11, 500, tracking: 1.32)
                }
                .foregroundStyle(theme.ink).padding(.top, 38).padding(.bottom, 13)
                ForEach(g.2, id: \.title) { r in
                    row(r, selected: r.key == shown, theme) {
                        if let m = TrackScreen.Metric(rawValue: r.key) { withAnimation(.easeOut(duration: 0.2)) { pick = m } }
                    }
                }
            }
            if !s.goals.isEmpty {
                Rule(theme: theme).padding(.top, 38)
                ForEach(s.goals, id: \.label) { g in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(g.label).studio(16, 500)
                        Text(g.line).studio(13, 500).opacity(0.8)
                    }
                    .foregroundStyle(theme.ink).padding(.vertical, 16).frame(maxWidth: .infinity, alignment: .leading)
                    .overlay(alignment: .leading) { Rectangle().fill(theme.ink).frame(width: 4).offset(x: -8) }
                }
            }
        }
        .padding(.horizontal, gutter).padding(.top, 16.5)
    }

    private func row(_ r: TrackScreen.Row, selected: Bool, _ theme: Theme, tap: @escaping () -> Void) -> some View {
        let big = r.spark.isEmpty
        return Button(action: tap) {
            VStack(spacing: 0) {
                Rule(theme: theme)
                HStack(spacing: 0) {
                    TrackIcon(name: r.icon).foregroundStyle(theme.ink.opacity(0.75)).frame(width: 24, height: 24).padding(.leading, 2).frame(width: 40, alignment: .leading)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(r.title.uppercased()).studio(11, 500, tracking: 0.99)
                        HStack(alignment: .firstTextBaseline, spacing: 4) {
                            Text(r.value).studio(big ? 26 : 22, 500, tracking: -0.5)
                            if let u = r.unit { Text(u).studio(big ? 13 : 14, 500).opacity(big ? 0.8 : 1) }
                        }
                    }
                    .foregroundStyle(theme.ink)
                    Spacer(minLength: 6)
                    if !r.spark.isEmpty { Spark(values: r.spark).stroke(theme.ink.opacity(0.7), lineWidth: 1).frame(width: 62, height: 24).padding(.trailing, 12) }
                    if let d = r.delta {
                        Text(d.text).studio(12, 500)
                            .foregroundStyle(d.good ? theme.paper : theme.ink)
                            .frame(width: 50, height: 25)
                            .background(Capsule().fill(d.good ? theme.ink : .clear))
                            .overlay(Capsule().strokeBorder(d.good ? .clear : theme.ink.opacity(0.4), lineWidth: 1))
                    }
                }
                .frame(height: big ? 77 : 69)
            }
            .overlay(alignment: .leading) { if selected { Rectangle().fill(theme.ink).frame(width: 4).padding(.vertical, 0).offset(x: -8) } }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// A sparkline over the values, edge to edge.
struct Spark: Shape {
    let values: [Double]
    func path(in r: CGRect) -> Path {
        var p = Path()
        guard values.count > 1, let lo = values.min(), let hi = values.max() else { return p }
        let span = max(hi - lo, 0.0001)
        for (i, v) in values.enumerated() {
            let pt = CGPoint(x: r.minX + r.width * CGFloat(i) / CGFloat(values.count - 1), y: r.maxY - r.height * CGFloat((v - lo) / span))
            if i == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
        }
        return p
    }
}

/// The row icons, from SF Symbols close to the old app's.
struct TrackIcon: View {
    let name: String
    var body: some View {
        let sym = ["bolt": "bolt.fill", "heart": "heart.fill", "bed": "bed.double.fill", "drop": "drop.fill", "scale": "scalemass.fill",
                   "pct": "percent", "dumb": "dumbbell.fill", "vo2": "stopwatch", "run": "figure.run", "skill": "square.3.layers.3d",
                   "mob": "figure.stand"][name] ?? "circle"
        Image(systemName: sym).resizable().scaledToFit()
    }
}

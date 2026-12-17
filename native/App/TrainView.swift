import SwiftUI
import AppCore

/* Train: the old app's Workouts tab, Today view. The session card on the band (what today is,
   whether it is under way, the one button), the session-type pills, and the planned lifts
   with the weight the progression aims for. Layout and copy from the current app's Studio
   look (stSessHero, previewWorkout), measured off its screenshots at 390 pt wide. */
struct TrainView: View {
    @Environment(AppModel.self) private var app
    let topInset: CGFloat
    @State private var week = false

    var body: some View {
        let theme = app.theme
        let s = TrainScreen(app.today)
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                TabHeader(theme: theme, tab: .train, dateLine: s.dateLine)
                segment(theme).padding(.top, 13)
                if !Onboarding.isSetUp(app.records) {
                    OnboardingPanel()
                } else {
                hero(s, theme)
                typePills(s, theme).padding(.top, 40)
                if let h = s.heading {
                    VStack(alignment: .leading, spacing: 0) {
                        Rule(theme: theme)
                        Text(h.uppercased()).studio(12, 500, tracking: 1.2).foregroundStyle(theme.ink).padding(.top, 14)
                        VStack(spacing: 0) {
                            ForEach(Array(s.rows.enumerated()), id: \.offset) { i, r in
                                if i > 0 { Rule(theme: theme) }
                                row(r, theme)
                            }
                        }
                        .padding(.top, 3.5)
                    }
                    .padding(.horizontal, gutter)
                    .padding(.top, 14)
                }
                }
                Spacer(minLength: 120)
            }
            .padding(.top, topInset)
            .background(alignment: .top) {
                BandBackground(color: theme.band(.train), paper: theme.paper, solidEnd: topInset + 192, fadeEnd: topInset + 377)
            }
        }
        .scrollIndicators(.hidden)
        .background(theme.paper)
    }

    private func segment(_ theme: Theme) -> some View {
        HStack(alignment: .top, spacing: 19.7) {
            ForEach(["Today", "Week"], id: \.self) { w in
                let on = (w == "Week") == week
                Button { week = (w == "Week") } label: {
                    VStack(alignment: .leading, spacing: 0) {
                        Text(w).studio(12, 500, tracking: 0.24)
                            .foregroundStyle(on ? (theme.mode == .black ? theme.accent(.train) : theme.ink) : theme.ink.opacity(0.8))
                        Rectangle().fill(on ? (theme.mode == .black ? theme.accent(.train) : theme.ink) : .clear)
                            .frame(height: 2).padding(.top, 4.9)
                    }
                    .fixedSize()
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.leading, gutter)
    }

    private func hero(_ s: TrainScreen, _ theme: Theme) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(s.label.uppercased()).studio(10, 500, tracking: 0.9).foregroundStyle(theme.ink)
            Text(s.title).studio(58, 300, tracking: -1.74).foregroundStyle(theme.title(.train))
                .lineLimit(2).padding(.leading, -2).padding(.top, 2.9)
            if let big = s.bigMinutes {
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text(big).studio(117, 200, tracking: -7.02)
                    Text("min").studio(22, 400, tracking: -0.22)
                }
                .foregroundStyle(theme.ink).padding(.leading, -4)
                if let l = s.line { TickLine(theme: theme, tall: l.tall, on: Array(repeating: false, count: l.tall.count), left: l.left, right: l.right).padding(.top, 16) }
            }
            if let c = s.caption {
                Text(c).studio(13, 500).foregroundStyle(theme.ink.opacity(0.88)).padding(.top, 7.8)
            }
            PillButton(title: s.button, theme: theme) { app.logStage = .warmup; app.logOpen = true }
                .padding(.top, 48.3)
        }
        .padding(.horizontal, gutter)
        .padding(.top, 55.6)
    }

    private func typePills(_ s: TrainScreen, _ theme: Theme) -> some View {
        HStack(spacing: 6) {
            ForEach([("strength", "Strength"), ("run", "Run"), ("mobility", "Mobility")], id: \.0) { type, label in
                let on = type == s.sessionType
                HStack(spacing: 7) {
                    TypeIcon(type: type).frame(width: 18, height: 18)
                    Text(label).studio(15, 500)
                }
                .foregroundStyle(on ? theme.paper : theme.ink)
                .padding(.horizontal, 14)
                .frame(height: 40)
                .background(Capsule().fill(on ? theme.ink : .clear))
                .overlay(Capsule().strokeBorder(on ? theme.ink : theme.line, lineWidth: 1))
            }
        }
        .padding(.leading, gutter)
    }

    private func row(_ r: TrainScreen.Row, _ theme: Theme) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Text(r.name).studio(20, 500).lineSpacing(0.8).foregroundStyle(theme.ink)
                .frame(maxWidth: .infinity, alignment: .leading)
            VStack(alignment: .trailing, spacing: 0) {
                Text(r.dose).studio(16, 500).foregroundStyle(theme.ink)
                if let sub = r.sub { Text(sub).studio(12, 500).foregroundStyle(theme.ink.opacity(0.65)).padding(.top, 0.6) }
            }
            .padding(.top, 3)
            .fixedSize()
        }
        .padding(.top, 14)
        .padding(.bottom, 14)
    }
}

/// One line of ticks under a big number: a tall tick starts each part, ink up to what is done.
struct TickLine: View {
    let theme: Theme
    let tall: [Bool]
    let on: [Bool]
    var left: String? = nil
    var right: String? = nil
    var body: some View {
        VStack(spacing: 8) {
            HStack(alignment: .bottom, spacing: 0) {
                ForEach(Array(tall.enumerated()), id: \.offset) { i, t in
                    if i > 0 { Spacer(minLength: 0) }
                    Rectangle().fill(theme.ink).frame(width: 1.5, height: t ? 22 : 12).opacity(on[i] ? 1 : 0.22)
                }
            }
            .frame(height: 22)
            if left != nil || right != nil {
                HStack {
                    Text((left ?? "").uppercased()); Spacer(); Text((right ?? "").uppercased())
                }
                .studio11dim(theme)
            }
        }
    }
}

extension View {
    func studio11dim(_ theme: Theme) -> some View {
        self.font(Inter.font(11, 500)).tracking(1.32).foregroundStyle(theme.dim)
    }
}

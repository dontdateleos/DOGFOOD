import SwiftUI
import AppCore

/* The first run (the old app's fr-steps), on Train while nothing is set up: what you train for,
   how far you can run or which muscles to bring up, how often (the days it picks, which you can
   change, and two a day), how long, then your weight (optional) and Build my first week. The
   steps and the records they write are AppCore's Onboarding; the week comes from the planner. */
struct OnboardingPanel: View {
    @Environment(AppModel.self) private var app
    @State private var o = Onboarding()
    @State private var weight = ""
    @State private var result: String? = nil

    var body: some View {
        let theme = app.theme.on(.train)
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(o.progress.uppercased()).kicker().foregroundStyle(theme.ink)
                Spacer()
                if o.step != .goal {
                    // A 44 pt target round the small word.
                    Button { o.back() } label: {
                        Text("\u{2039} BACK").studio(11, 500, tracking: 1.1).foregroundStyle(theme.ink).accessibilityLabel("Back")
                            .padding(.vertical, 14).padding(.horizontal, 12).contentShape(Rectangle())
                            .padding(.vertical, -14).padding(.horizontal, -12)
                    }
                    .buttonStyle(.studio)
                }
            }
            if o.step == .done { done(theme) } else { question(theme) }
        }
        .padding(.horizontal, gutter).padding(.top, 17)
    }

    private func question(_ theme: Theme) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(Onboarding.questions[o.step] ?? "").studio(27, 300, tracking: -0.4).foregroundStyle(theme.ink)
                .fixedSize(horizontal: false, vertical: true).padding(.top, 23)
            VStack(alignment: .leading, spacing: 14) {
                ForEach(Onboarding.answers[o.step] ?? [], id: \.value) { a in
                    let on = o.picked[o.step] == a.value
                    Button { o.pick(a.value, today: app.day.today) } label: {
                        HStack(spacing: 7) {
                            Image(systemName: "arrow.right").font(.system(size: 22, weight: .medium)).accessibilityHidden(true)
                            Text(app.units.dose(a.label)).studio(27, 300, tracking: -0.4)
                        }
                        .foregroundStyle(theme.ink).opacity(o.picked[o.step] == nil || on ? 1 : 0.45)
                        .lineBox(33.5)
                        .padding(.vertical, 6).contentShape(Rectangle()).padding(.vertical, -6)
                    }
                    .buttonStyle(.studio)
                    .accessibilityLabel(app.units.dose(a.label))
                    .accessibilityAddTraits(on ? [.isSelected] : [])
                }
            }
            .padding(.top, 22).padding(.leading, 2)
            // An empty first run: a quiet way to see the whole app filled in with made-up data.
            if o.step == .goal && app.sampleOffered {
                Button { app.loadSample() } label: {
                    LinkLabel("Try with sample data").foregroundStyle(theme.dim)
                        .padding(.vertical, 10).contentShape(Rectangle()).padding(.vertical, -10)
                }
                .buttonStyle(.studio)
                .padding(.top, 26)
                .accessibilityHint("Fills the app with made-up history. Clear it in Settings.")
            }
            if o.step == .muscles {
                Text("Pick single muscles any time in Plan \u{203A} Program.").studio(13, 500).foregroundStyle(theme.dim).padding(.top, 18)
            }
            if o.step == .often, o.picked[.often] != nil { daysAside(theme).padding(.top, 26) }
        }
    }

    private func daysAside(_ theme: Theme) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            (Text(o.daysSaid).bold() + Text(". Tap to change.")).font(Inter.font(14, 500)).foregroundStyle(theme.ink)
            HStack(spacing: 6) {
                ForEach(ProgramSetup.weekdays, id: \.self) { d in
                    let on = o.days.contains(d)
                    Button { o.toggle(d) } label: {
                        Text(d).studio(12, 500).foregroundStyle(on ? theme.paper : theme.ink)
                            .frame(maxWidth: .infinity).frame(height: 34).background(Capsule().fill(on ? theme.ink : .clear))
                            .overlay(Capsule().strokeBorder(theme.ink.opacity(on ? 1 : 0.4), lineWidth: 1))
                            .padding(.vertical, 5).contentShape(Rectangle())
                    }
                    .buttonStyle(.studio)
                    .accessibilityLabel(d)
                    .accessibilityAddTraits(on ? [.isSelected] : [])
                }
            }
            Button { o.twoSessionOk.toggle() } label: {
                HStack(spacing: 12) { TickCircle(on: o.twoSessionOk, theme: theme); Text("Two sessions in one day is fine").studio(14, 500).foregroundStyle(theme.ink); Spacer(minLength: 0) }.frame(minHeight: 24).tapArea(10)
            }
            .buttonStyle(.studio)
            .accessibilityAddTraits(o.twoSessionOk ? [.isSelected] : [])
            PillButton(title: "Continue", theme: theme) { o.next() }
        }
    }

    private func done(_ theme: Theme) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("That is everything.").studio(27, 300, tracking: -0.4).foregroundStyle(theme.ink).padding(.top, 34)
            Text("And roughly what do you weigh?").studio(15, 500).foregroundStyle(theme.ink).padding(.top, 26)
            HStack(spacing: 12) {
                TextField("", text: $weight, prompt: Text(app.units.w).foregroundStyle(theme.dim)).keyboardType(.decimalPad).font(Inter.font(16, 500)).foregroundStyle(theme.ink).tint(theme.ink).frame(width: 90)
                    .padding(.horizontal, 12).frame(height: 40).overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(theme.line))
                Text("optional, for strength standards").studio(12.5, 500).foregroundStyle(theme.dim)
            }
            .padding(.top, 10)
            PillButton(title: "Build my first week", theme: theme) { build() }.padding(.top, 26)
            Text("You can change this plan later in Plan \u{203A} Program.").studio(13, 500).foregroundStyle(theme.dim).padding(.top, 14)
            if let r = result { Text(r).studio(13.5, 500).foregroundStyle(theme.ink).padding(.top, 10) }
            Text("All of it changeable afterwards.").studio(13, 500).foregroundStyle(theme.dim).padding(.top, 16)
        }
    }

    private func build() {
        var x = o
        x.weight = app.units.kg(fromInput: weight)
        let b = x.build(day: app.day, records: app.records, content: app.content)
        result = b.message
        if !b.writes.isEmpty { app.write(b.writes) }
    }
}

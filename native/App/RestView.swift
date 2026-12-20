import SwiftUI
import AppCore

/* The rest between sets: the current app's full-screen countdown (#s2rest) in its Studio look.
   Close at the top left, Rest, one big number, fifty ticks in ink for the time still left with
   0:00 and the whole rest under them, and the Smart rest switch (settings:smartRest, from the
   next set: rest set by the lift, or 90 s); at the foot the next set, +30s and Skip. Close hides
   it and the rest runs on; Skip ends it. Measured off the current app at 390 pt wide. */
struct RestView: View {
    let theme: Theme
    let timer: RestTimer
    let nowMs: Double
    let next: (name: String, line: String)?
    let close: () -> Void
    let addThirty: () -> Void
    let skip: () -> Void
    var smartRest = true
    var toggleSmart: () -> Void = {}

    var body: some View {
            ZStack(alignment: .topLeading) {
                theme.paper.ignoresSafeArea()
                VStack(alignment: .leading, spacing: 0) {
                    Button(action: close) {
                        Circle().strokeBorder(theme.line, lineWidth: 1).frame(width: 46, height: 46)
                            .overlay(CloseMark().stroke(theme.ink, style: StrokeStyle(lineWidth: 1.6, lineCap: .round)).frame(width: 20, height: 20))
                            .contentShape(Circle())
                    }
                    .buttonStyle(.studio)
                    .accessibilityLabel("Close")
                    .padding(.leading, 16).padding(.top, 16)
                    Text("REST").studio(12, 500, tracking: 1.68).lineBox(15).padding(.top, 52).padding(.leading, gutter).accessibilityHidden(true)
                    Text(timer.clock(nowMs)).studio(132.6, 200, tracking: -7.956)
                        .frame(height: 132.6).padding(.top, 4).padding(.leading, gutter - 1)
                        .accessibilityLabel("Rest, \(timer.clock(nowMs)) left")
                        .accessibilityAddTraits(.updatesFrequently)
                    ticks.padding(.top, 22).padding(.horizontal, gutter).accessibilityHidden(true)
                    smartSwitch.padding(.top, 26).padding(.horizontal, gutter)
                    Spacer(minLength: 0)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .foregroundStyle(theme.ink)
                VStack(alignment: .leading, spacing: 0) {
                    Spacer(minLength: 0)
                    if let n = next {
                        Rule(theme: theme)
                        Text("NEXT").studio(13, 500, tracking: 1.56).lineBox(16).padding(.top, 16).accessibilityLabel("Next")
                        Text(n.name).studio(28, 300, tracking: -1.12).lineSpacing(-4.5).fixedSize(horizontal: false, vertical: true).padding(.top, 4)
                        Text(n.line).studio(16, 500).lineBox(20).padding(.top, 3)
                    }
                    HStack(spacing: 12) {
                        Button(action: addThirty) {
                            Text("+30S").studio(13, 500, tracking: 1.56).frame(maxWidth: .infinity).lineBox(48)
                                .overlay(Capsule().strokeBorder(theme.ink, lineWidth: 1))
                        }
                        .accessibilityLabel("Add 30 seconds")
                        // The current app paints Skip's word in the pill's own colour, so it cannot
                        // be read; here it is in paper on ink.
                        Button(action: skip) {
                            Text("SKIP").studio(13, 500, tracking: 1.56).foregroundStyle(theme.paper).frame(maxWidth: .infinity).lineBox(48)
                                .background(Capsule().fill(theme.ink))
                        }
                        .accessibilityLabel("Skip rest")
                    }
                    .buttonStyle(.studio)
                    .padding(.top, 22)
                }
                .foregroundStyle(theme.ink)
                .padding(.horizontal, gutter)
                .padding(.bottom, 18)
                .frame(maxWidth: .infinity, alignment: .leading)
                .ignoresSafeArea(edges: .bottom)
            }
    }

    /// Smart rest, where it acts: on, each lift sets its own rest; off, 90 s. From the next set.
    private var smartSwitch: some View {
        Button(action: toggleSmart) {
            HStack(spacing: 12) {
                TickCircle(on: smartRest, theme: theme, size: 18)
                Text("Smart rest").studio(13, 500)
                Text(smartRest ? "Set by the lift" : "90 s every set").studio(13, 400).opacity(0.7)
                Spacer(minLength: 0)
            }
            .frame(height: 34).contentShape(Rectangle())
        }
        .buttonStyle(.studio)
        .accessibilityLabel("Smart rest, " + (smartRest ? "on" : "off"))
    }

    /// Fifty ticks, every fifth tall; ink for the time still left.
    private var ticks: some View {
        let on = timer.ticksOn(nowMs)
        return VStack(spacing: 8) {
            HStack(alignment: .bottom, spacing: 0) {
                ForEach(0..<50, id: \.self) { i in
                    if i > 0 { Spacer(minLength: 0) }
                    // A tick that runs out fades over 250 ms (the web's opacity .25s), not at once.
                    Rectangle().fill(theme.ink).frame(width: 1.5, height: (i + 1) % 5 == 0 ? 22 : 12).opacity(i < on ? 1 : 0.22)
                        .animation(MotionShots.still ? nil : .easeInOut(duration: 0.25), value: i < on)
                }
            }
            .frame(height: 22)
            HStack {
                Text("0:00"); Spacer(); Text(timer.totalText)
            }
            .font(Inter.font(11, 500)).frame(height: 11)
        }
    }
}

/// The close cross, viewBox 24 × 24 ("M6 6l12 12M18 6L6 18").
struct CloseMark: Shape {
    func path(in r: CGRect) -> Path {
        let s = r.width / 24
        var p = Path()
        p.move(to: CGPoint(x: r.minX + 6 * s, y: r.minY + 6 * s)); p.addLine(to: CGPoint(x: r.minX + 18 * s, y: r.minY + 18 * s))
        p.move(to: CGPoint(x: r.minX + 18 * s, y: r.minY + 6 * s)); p.addLine(to: CGPoint(x: r.minX + 6 * s, y: r.minY + 18 * s))
        return p
    }
}

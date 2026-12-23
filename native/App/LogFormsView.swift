import SwiftUI
import AppCore
import Engine
import StoreCore

/* The log sheet for a run and for a stretch session (the old app's run and mobility forms in its
   Studio layer): the run as type chips, the pace in big thin figures, km and min, a note and the
   last run; stretching as the guided card (the Flow bar) over the rows, each with its set ticks.
   The bar at the bottom saves. The model is AppCore's RunLog, StretchLog and StretchFlow. */

/// The ink bar at the bottom of the sheet: what is being logged, a line, and its button.
struct FormBar: View {
    let theme: Theme
    let title: String
    let line: String
    let button: String
    let action: () -> Void
    var body: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).studio(17, 500).lineLimit(1).truncationMode(.tail)
                Text(line).studio(11, 500, tracking: 0.66).opacity(0.65)
            }
            .foregroundStyle(theme.paper)
            .frame(maxWidth: .infinity, alignment: .leading)
            Button(action: action) {
                Text(button.uppercased()).kicker().foregroundStyle(theme.ink)
                    .padding(.horizontal, 22).frame(height: 44)
                    .background(Capsule().fill(theme.paper))
                    .overlay(Capsule().strokeBorder(theme.line, lineWidth: 1))
            }
            .buttonStyle(.studio)
            .accessibilityLabel(button)
        }
        .padding(.leading, 20).padding(.trailing, 10)
        .frame(height: 64)
        .background(Capsule().fill(theme.ink))
    }
}

/// A number box: the figure over a hairline, its unit as a small label above; a tap opens its wheel.
private struct WheelField: View {
    let theme: Theme
    let label: String
    let text: String
    var width: CGFloat = 64
    var size: CGFloat = 25
    let tap: () -> Void
    var body: some View {
        Button(action: tap) {
            VStack(alignment: .leading, spacing: 10) {
                if !label.isEmpty { Text(label.uppercased()).studio(11, 500, tracking: 1.1).foregroundStyle(theme.dim) }
                Text(text.isEmpty ? "0" : text)
                    .font(Inter.font(size, 300)).foregroundStyle(text.isEmpty ? theme.dim : theme.ink)
                    .lineLimit(1).minimumScaleFactor(0.6)
                    .padding(.bottom, 8)
                    .frame(width: width, alignment: .leading)
                    .overlay(alignment: .bottom) { Rectangle().fill(theme.line).frame(height: 1) }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.studio)
        .accessibilityLabel(label)
        .accessibilityValue(text.isEmpty ? "empty" : text)
    }
}

/// The run's time, typed: minutes, or mm:ss or h:mm:ss (RunLog.minutesText), drawn as a WheelField.
private struct MinutesField: View {
    let theme: Theme
    @Binding var text: String
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("MIN").studio(11, 500, tracking: 1.1).foregroundStyle(theme.dim)
            TextField("", text: $text, prompt: Text("min or mm:ss").font(Inter.font(15, 300)).foregroundColor(theme.dim))
                .font(Inter.font(25, 300)).foregroundStyle(theme.ink)
                .keyboardType(.numbersAndPunctuation).autocorrectionDisabled()
                .lineLimit(1).minimumScaleFactor(0.6)
                .padding(.bottom, 8)
                .frame(width: 130, alignment: .leading)
                .overlay(alignment: .bottom) { Rectangle().fill(theme.line).frame(height: 1) }
                .accessibilityLabel("Minutes")
                .accessibilityHint("Minutes, or minutes and seconds like 27:30")
        }
    }
}

// MARK: a run

struct RunLogPanel: View {
    let theme: Theme
    @Binding var log: RunLog
    @State private var wheel: WheelRequest? = nil
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let p = log.plan {
                (Text("Plan ").font(Inter.font(14, 600)) + Text(p).font(Inter.font(14, 400)))
                    .foregroundStyle(theme.ink).padding(.top, 22)
            }
            // The type as chips, wrapping onto a second row.
            TrainChipLayout(spacing: 8) {
                ForEach(RunLog.types, id: \.key) { k, label in
                    let on = log.runType == k
                    Button { log.pick(k) } label: {
                        ChipLabel(label: label, on: on, theme: theme)
                    }
                    .buttonStyle(.studio)
                    .accessibilityLabel(label)
                    .accessibilityAddTraits(on ? [.isSelected] : [])
                }
            }
            .padding(.top, 28)
            // The pace, the big figure, over the distance and time it is worked out from.
            if let p = log.pace {
                Text("Pace".uppercased()).studio(11, 500, tracking: 1.1).foregroundStyle(theme.ink).padding(.top, 44)
                HStack(alignment: .lastTextBaseline, spacing: 4) {
                    Text(p.replacingOccurrences(of: log.units.perD, with: "")).studio(96, 200, tracking: -4).foregroundStyle(theme.ink)
                    Text(log.units.perD).studio(26, 300).foregroundStyle(theme.dim)
                }
                .padding(.top, 2).padding(.leading, -3)
                Rule(theme: theme).padding(.top, 14)
            }
            HStack(alignment: .top, spacing: 56) {
                // The distance is dialed (wireWheelField: 0–60 km, or 0–40 mi, by 0.1); the time is
                // typed, as minutes or a clock ("27:30", "1:05:30"), so the keyboard has the colon.
                WheelField(theme: theme, label: log.units.d, text: log.distance) { wheel = WheelRequest(wheel: log.units.distanceWheel, field: log.distance) { [b = $log] t in b.wrappedValue.distance = t } }
                MinutesField(theme: theme, text: $log.minutes)
            }
            .padding(.top, log.pace == nil ? 40 : 26)
            Rule(theme: theme).padding(.top, 18)
            TextField("Notes", text: $log.notes)
                .font(Inter.font(17, 300)).foregroundStyle(theme.ink)
                .padding(.top, 30).padding(.bottom, 12)
                .overlay(alignment: .bottom) { Rectangle().fill(theme.line).frame(height: 1) }
            if let l = log.lastRun {
                Text(l).studio(12, 500, tracking: 0.36).foregroundStyle(theme.dim).padding(.top, 18)
            }
        }
        .padding(.horizontal, gutter)
        .wheelPicker($wheel)
    }
}

// MARK: cardio other than a run

/// The machine as chips, the minutes in three parts (filled in as last time), what the machine
/// was set to, and the calories: worked out until you put in the machine's own.
struct CardioLogPanel: View {
    let theme: Theme
    @Binding var log: CardioLog
    @State private var wheel: WheelRequest? = nil
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            TrainChipLayout(spacing: 8) {
                ForEach(CardioKind.all, id: \.key) { k in chip(k.label, log.machine == k.key) { log.pick(k.key) } }
            }
            .padding(.top, 28)
            // Saved already: this corrects it. A second go on the same machine is its own session.
            if log.canStartAnother {
                Button { log.another(); Haptics.play(.tick) } label: { LinkLabel("Log another").foregroundStyle(theme.ink) }
                    .buttonStyle(.studio).padding(.top, 18)
            }
            Text("MINUTES").studio(11, 500, tracking: 1.1).foregroundStyle(theme.ink).padding(.top, 40)
            Text(JS.str(JS.round(log.minutes))).studio(96, 200, tracking: -4).foregroundStyle(theme.ink)
                .padding(.top, 2).padding(.leading, -3)
                .accessibilityLabel("\(JS.str(JS.round(log.minutes))) minutes")
            if let l = log.lastLine {
                Text(l).studio(12, 500, tracking: 0.36).foregroundStyle(theme.dim).padding(.top, 2)
            }
            Rule(theme: theme).padding(.top, 14)
            HStack(alignment: .top, spacing: 32) {
                field("Warm-up", log.warm, CardioLog.minutesWheel) { $log.wrappedValue.warm = $0 }
                field("Main", log.main, CardioLog.minutesWheel) { $log.wrappedValue.main = $0 }
                field("Cooldown", log.cool, CardioLog.minutesWheel) { $log.wrappedValue.cool = $0 }
            }
            .padding(.top, 26)
            HStack(alignment: .top, spacing: 32) {
                if let l = log.kind.level { field(l, log.level, log.levelWheel) { $log.wrappedValue.level = $0 } }
                if log.kind.hasDistance { field(log.units.d, log.distance, log.units.distanceWheel) { $log.wrappedValue.distance = $0 } }
                field("kcal", log.kcalText.isEmpty ? "~" + JS.str(log.kcalGuess) : log.kcalText, CardioLog.kcalWheel, start: JS.str(log.kcal)) { $log.wrappedValue.kcalText = $0 }
            }
            .padding(.top, 28)
            Text("HOW HARD").studio(11, 500, tracking: 1.1).foregroundStyle(theme.dim).padding(.top, 30)
            TrainChipLayout(spacing: 8) {
                ForEach(CardioKind.efforts, id: \.key) { k, label in chip(label, log.effort == k) { log.effort = k } }
            }
            .padding(.top, 12)
            TextField("Notes", text: $log.notes)
                .font(Inter.font(17, 300)).foregroundStyle(theme.ink)
                .padding(.top, 30).padding(.bottom, 12)
                .overlay(alignment: .bottom) { Rectangle().fill(theme.line).frame(height: 1) }
        }
        .padding(.horizontal, gutter)
        .wheelPicker($wheel)
    }

    private func chip(_ label: String, _ on: Bool, _ tap: @escaping () -> Void) -> some View {
        Button(action: tap) { ChipLabel(label: label, on: on, theme: theme) }
            .buttonStyle(.studio)
            .accessibilityLabel(label)
            .accessibilityAddTraits(on ? [.isSelected] : [])
    }
    private func field(_ label: String, _ text: String, _ w: Wheel, start: String? = nil, _ commit: @escaping (String) -> Void) -> some View {
        WheelField(theme: theme, label: label, text: text, width: 78) { wheel = WheelRequest(wheel: w, field: start ?? text, commit: commit) }
    }
}

// MARK: stretching

struct StretchLogPanel: View {
    let theme: Theme
    @Binding var log: StretchLog
    @Binding var flow: StretchFlow
    let nowMs: () -> Double
    /// A row taken out, for the sheet's Undo.
    var onRemove: ((StretchLog.Row, Int) -> Void)? = nil
    /// The wheel open on a row's sets or its hold / reps (wireWheelField).
    @State private var wheel: WheelRequest? = nil
    @State private var areaFor: Int? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            TimelineView(.periodic(from: .now, by: 0.25)) { ctx in
                flowCard(ctx.date)
            }
            .padding(.top, 26)
            ForEach(Array(log.rows.enumerated()), id: \.offset) { i, r in
                Rule(theme: theme).padding(.top, i == 0 ? 14 : 0)
                row(i, r)
            }
            Button { log.addRow() } label: {
                Text("Add a stretch".uppercased()).kicker().foregroundStyle(theme.ink)
                    .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading).contentShape(Rectangle())
            }
            .buttonStyle(.studio)
            .padding(.top, 6)
        }
        .padding(.horizontal, gutter)
        // The quarter-second step of a running hold.
        .task(id: flow.mode) {
            while !Task.isCancelled, flow.mode == .hold || flow.mode == .rest {
                try? await Task.sleep(for: .milliseconds(250))
                if flow.step(&log, nowMs: nowMs()) { Haptics.play(.success) }
            }
        }
        .wheelPicker($wheel)
        .confirmationDialog("Area", isPresented: Binding(get: { areaFor != nil }, set: { if !$0 { areaFor = nil } }), titleVisibility: .visible) {
            if let i = areaFor {
                ForEach(log.areaLabels, id: \.key) { a in Button(a.label) { if log.rows.indices.contains(i) { log.rows[i].area = a.key }; areaFor = nil } }
            }
        }
    }

    @ViewBuilder private func flowCard(_ date: Date) -> some View {
        if let c = flow.card(log, nowMs: date.timeIntervalSince1970 * 1000) {
            VStack(alignment: .leading, spacing: 0) {
                Text(c.kicker.uppercased()).studio(11, 500, tracking: 1.32).foregroundStyle(theme.dim)
                // Hyphens that do not break ("front-to-back" stays whole on its line).
                Text(c.name.replacingOccurrences(of: "-", with: "\u{2011}")).studio(34, 300, tracking: -0.68).foregroundStyle(theme.ink).lineSpacing(-2)
                    .fixedSize(horizontal: false, vertical: true).padding(.top, 12)
                Text(c.detail).studio(14, 300).foregroundStyle(theme.dim).padding(.top, 4)
                if !c.clock.isEmpty {
                    Text(c.clock).studio(84, 200, tracking: -3).foregroundStyle(theme.ink).lineLimit(1).minimumScaleFactor(0.5).padding(.top, 8)
                }
                // The bar: how far into a timed hold (a set of reps has none).
                if c.showsBar {
                    GeometryReader { g in
                        ZStack(alignment: .leading) {
                            Rectangle().fill(theme.line).frame(height: 1)
                            Rectangle().fill(theme.ink).frame(width: g.size.width * c.bar, height: 2)
                        }
                    }
                    .frame(height: 2).padding(.top, 10)
                }
                if let main = c.buttons.first(where: \.main) {
                    PillButton(title: main.title, theme: theme, size: .wide) { act(main.act) }
                        .padding(.top, 18)
                }
                HStack(spacing: 0) {
                    ForEach(c.buttons.filter { !$0.main }, id: \.act) { b in
                        Button { act(b.act) } label: {
                            Text(b.title.uppercased()).kicker().foregroundStyle(theme.ink)
                                .frame(maxWidth: .infinity, minHeight: 44).contentShape(Rectangle())
                        }
                        .buttonStyle(.studio)
                    }
                }
                .padding(.top, 8)
                if let nx = c.next {
                    HStack(spacing: 12) {
                        Text(nx).studio(13, 500).foregroundStyle(theme.dim).lineLimit(2).fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 8)
                        Button { flow.auto.toggle(); UserDefaults.standard.set(flow.auto ? "on" : "off", forKey: "flow:auto") } label: {
                            HStack(spacing: 10) {
                                ZStack {
                                    Circle().fill(flow.auto ? theme.ink : Color.clear)
                                    Circle().strokeBorder(theme.ink, lineWidth: 1.2)
                                    if flow.auto { TickMark().stroke(theme.paper, style: StrokeStyle(lineWidth: 1.6, lineCap: .round, lineJoin: .round)).frame(width: 11, height: 11) }
                                }
                                .frame(width: 20, height: 20)
                                Text("Auto-start next".uppercased()).studio(11, 500, tracking: 1.1).foregroundStyle(theme.ink)
                            }
                            .tapArea(12)
                        }
                        .buttonStyle(.studio)
                        .accessibilityAddTraits(flow.auto ? .isSelected : [])
                    }
                    .padding(.top, 14)
                }
            }
        }
    }


    private func act(_ a: String) {
        if flow.act(a, &log, nowMs: nowMs()) { Haptics.play(.success) }
    }

    private func row(_ i: Int, _ r: StretchLog.Row) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                if r.skill != nil {
                    Text(r.displayName).studio(22, 300, tracking: -0.22).foregroundStyle(theme.ink).lineLimit(3)
                        .fixedSize(horizontal: false, vertical: true)
                } else {
                    // Wraps rather than cutting the name short.
                    TextField("stretch", text: Binding(get: { log.rows[safe: i]?.name ?? "" }, set: { if log.rows.indices.contains(i) { log.rows[i].name = $0 } }), axis: .vertical)
                        .lineLimit(1...3)
                        .font(Inter.font(22, 300)).foregroundStyle(theme.ink)
                }
                Spacer(minLength: 8)
                Button {
                    let gone = log.rows[safe: i]
                    // The guided card's skips move up with the rows.
                    flow.rowRemoved(i, from: log)
                    log.removeRow(i)
                    if let gone { onRemove?(gone, i) }
                } label: {
                    Image(systemName: "xmark").font(.system(size: 13, weight: .semibold)).foregroundStyle(theme.ink).frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.studio)
                .accessibilityLabel("Remove \(r.displayName)")
            }
            if let sk = r.skill {
                Text(StretchLog.skillLine(sk)).studio(12, 500, tracking: 0.36).foregroundStyle(theme.dim)
                if sk.bool("isReadinessTest") == true {
                    // Held it, or not yet: the answer is what moves the level (two across sessions).
                    HStack(spacing: 10) {
                        passButton(i, sk, true, "Held it")
                        passButton(i, sk, false, "Not yet")
                    }
                }
            } else {
                HStack(alignment: .lastTextBaseline, spacing: 12) {
                    box("\(r.sets)", unit: "sets") { dial(i, "sets") }
                    box("\(r.value)", unit: r.isReps ? "reps" : "secs") { dial(i, "value") }
                    Spacer()
                    Button { areaFor = i } label: {
                        HStack(spacing: 8) {
                            Text((log.areaLabel(r.area) ?? "area").uppercased()).studio(11, 500, tracking: 1.1).foregroundStyle(theme.dim)
                            Image(systemName: "chevron.down").font(.system(size: 12, weight: .semibold)).foregroundStyle(theme.ink).accessibilityHidden(true)
                        }
                        .tapArea(15)
                    }
                    .buttonStyle(.studio)
                }
            }
            // The set ticks.
            HStack(spacing: 10) {
                ForEach(Array(r.ticks.enumerated()), id: \.offset) { j, on in
                    Button { log.toggleTick(i, j) } label: {
                        ZStack {
                            // .s2-mt: a faint ring; the tick is ink when the set is done, faint when not.
                            Circle().strokeBorder(theme.ink.opacity(0.34), lineWidth: 1.2)
                            TickMark().stroke(theme.ink, style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round)).frame(width: 16, height: 16)
                                .opacity(on ? 1 : 0.35)
                        }
                        .frame(width: 44, height: 44).contentShape(Circle())
                    }
                    .buttonStyle(.studio)
                    .accessibilityLabel("Set \(j + 1) of \(r.displayName)")
                    .accessibilityAddTraits(on ? .isSelected : [])
                }
            }
            .padding(.top, 6)
        }
        .padding(.vertical, 16)
    }

    /// Dialed, not typed: Sets 0–8; Hold 5–180 s by 5, or Reps 1–50.
    private func dial(_ i: Int, _ field: String) {
        guard let r = log.rows[safe: i] else { return }
        let w: Wheel = field == "sets" ? .sets : (r.isReps ? .reps : .hold)
        wheel = WheelRequest(wheel: w, field: field == "sets" ? "\(r.sets)" : "\(r.value)") { [b = $log] t in
            guard let v = Int(t), b.wrappedValue.rows.indices.contains(i) else { return }
            if field == "sets" { b.wrappedValue.setSets(i, v) } else { b.wrappedValue.rows[i].value = v }
        }
    }

    private func passButton(_ i: Int, _ sk: JSONObject, _ p: Bool, _ label: String) -> some View {
        let on = sk.bool("passed") == p
        return Button { log.setPassed(i, p) } label: {
            Text(label).studio(13, 500)
                .foregroundStyle(on ? theme.paper : theme.ink)
                .padding(.horizontal, 16).frame(height: 36)
                .background(Capsule().fill(on ? theme.ink : Color.clear))
                .overlay(Capsule().strokeBorder(theme.ink, lineWidth: 1))
                .tapArea(4)
        }
        .buttonStyle(.studio)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private func box(_ v: String, unit: String, tap: @escaping () -> Void) -> some View {
        Button(action: tap) {
            HStack(alignment: .lastTextBaseline, spacing: 12) {
                Text(v).studio(22, 300).foregroundStyle(theme.ink)
                    .frame(width: 40).padding(.bottom, 6)
                    .overlay(alignment: .bottom) { Rectangle().fill(theme.line).frame(height: 1) }
                Text(unit.uppercased()).studio(11, 500, tracking: 1.1).foregroundStyle(theme.ink)
            }
            .tapArea(6)
        }
        .accessibilityLabel(unit).accessibilityValue(v)
        .buttonStyle(.studio)
    }
}

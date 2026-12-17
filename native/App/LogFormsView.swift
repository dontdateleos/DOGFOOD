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
                Text(button.uppercased()).studio(12, 500, tracking: 1.08).foregroundStyle(theme.ink)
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

/// A number box: the figure over a hairline, its unit as a small label above.
private struct UnderlineField: View {
    let theme: Theme
    let label: String
    @Binding var text: String
    var width: CGFloat = 64
    var size: CGFloat = 25
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if !label.isEmpty { Text(label.uppercased()).studio(11, 500, tracking: 1.1).foregroundStyle(theme.dim) }
            TextField("0", text: $text)
                .font(Inter.font(size, 300)).foregroundStyle(theme.ink)
                .keyboardType(.decimalPad)
                .padding(.bottom, 8)
                .frame(width: width, alignment: .leading)
                .overlay(alignment: .bottom) { Rectangle().fill(theme.line).frame(height: 1) }
        }
    }
}

// MARK: a run

struct RunLogPanel: View {
    let theme: Theme
    @Binding var log: RunLog
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let p = log.plan {
                (Text("Plan ").font(Inter.font(14, 600)) + Text(p).font(Inter.font(14, 400)))
                    .foregroundStyle(theme.ink).padding(.top, 22)
            }
            // The type as chips in one scrolling row.
            ScrollView(.horizontal) {
                HStack(spacing: 8) {
                    ForEach(RunLog.types, id: \.key) { k, label in
                        let on = log.runType == k
                        Button { log.pick(k) } label: {
                            Text(label.uppercased()).studio(12, 500, tracking: 1.08)
                                .foregroundStyle(on ? theme.paper : theme.ink)
                                .padding(.horizontal, 17).frame(height: 40)
                                .background(Capsule().fill(on ? theme.ink : Color.clear))
                                .overlay(Capsule().strokeBorder(on ? Color.clear : theme.line, lineWidth: 1))
                        }
                        .buttonStyle(.studio)
                        .accessibilityAddTraits(on ? .isSelected : [])
                    }
                }
                .padding(.horizontal, gutter)
            }
            .scrollIndicators(.hidden)
            .padding(.horizontal, -gutter)
            .padding(.top, 28)
            // The pace, the big figure, over the distance and time it is worked out from.
            if let p = log.pace {
                Text("Pace".uppercased()).studio(11, 500, tracking: 1.1).foregroundStyle(theme.ink).padding(.top, 44)
                HStack(alignment: .lastTextBaseline, spacing: 4) {
                    Text(p.replacingOccurrences(of: "/km", with: "")).studio(96, 200, tracking: -4).foregroundStyle(theme.ink)
                    Text("/km").studio(26, 300).foregroundStyle(theme.dim)
                }
                .padding(.top, 2).padding(.leading, -3)
                Rule(theme: theme).padding(.top, 14)
            }
            HStack(alignment: .top, spacing: 56) {
                UnderlineField(theme: theme, label: "km", text: $log.distance)
                UnderlineField(theme: theme, label: "min", text: $log.minutes)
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
    }
}

// MARK: stretching

struct StretchLogPanel: View {
    let theme: Theme
    @Binding var log: StretchLog
    @Binding var flow: StretchFlow
    let nowMs: () -> Double
    /// Which box is being typed into: the row, and "sets" or "value".
    @State private var editing: (row: Int, field: String)? = nil
    @State private var editText = ""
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
                Text("Add a stretch".uppercased()).studio(12, 500, tracking: 1.08).foregroundStyle(theme.ink)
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
        .alert(editTitle, isPresented: Binding(get: { editing != nil }, set: { if !$0 { editing = nil } })) {
            TextField("", text: $editText).keyboardType(.numberPad)
            Button("Done") {
                if let e = editing, let v = Int(editText.trimmingCharacters(in: .whitespaces)), v >= 0 {
                    if e.field == "sets" { log.setSets(e.row, min(8, v)) } else if log.rows.indices.contains(e.row) { log.rows[e.row].value = min(180, v) }
                }
                editing = nil
            }
            Button("Cancel", role: .cancel) { editing = nil }
        }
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
                Text(c.name).studio(34, 400, tracking: -0.68).foregroundStyle(theme.ink).lineSpacing(-2)
                    .fixedSize(horizontal: false, vertical: true).padding(.top, 12)
                Text(c.detail).studio(14, 300).foregroundStyle(theme.dim).padding(.top, 4)
                if !c.clock.isEmpty {
                    Text(c.clock).studio(84, 200, tracking: -3).foregroundStyle(theme.ink).lineLimit(1).minimumScaleFactor(0.5).padding(.top, 8)
                }
                // The bar: how far into the hold, or how many sets are done.
                GeometryReader { g in
                    ZStack(alignment: .leading) {
                        Rectangle().fill(theme.line).frame(height: 1)
                        Rectangle().fill(theme.ink).frame(width: g.size.width * c.bar, height: 2)
                    }
                }
                .frame(height: 2).padding(.top, 10)
                if let main = c.buttons.first(where: \.main) {
                    PillButton(title: main.title, theme: theme, height: 54, padding: 0, size: 13, tracking: 1.56, fullWidth: true) { act(main.act) }
                        .padding(.top, 18)
                }
                HStack(spacing: 0) {
                    ForEach(c.buttons.filter { !$0.main }, id: \.act) { b in
                        Button { act(b.act) } label: {
                            Text(b.title.uppercased()).studio(12, 500, tracking: 1.08).foregroundStyle(theme.ink)
                                .frame(maxWidth: .infinity, minHeight: 44).contentShape(Rectangle())
                        }
                        .buttonStyle(.studio)
                    }
                }
                .padding(.top, 8)
                if let nx = c.next {
                    HStack(spacing: 12) {
                        Text(nx).studio(13, 500).foregroundStyle(theme.dim).lineLimit(1).truncationMode(.tail)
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
                        }
                        .buttonStyle(.studio)
                        .accessibilityAddTraits(flow.auto ? .isSelected : [])
                    }
                    .padding(.top, 14)
                }
            }
        }
    }

    private var editTitle: String {
        guard let e = editing else { return "" }
        if e.field == "sets" { return "Sets" }
        return log.rows[safe: e.row]?.isReps == true ? "Reps" : "Hold (s)"
    }

    private func act(_ a: String) {
        if flow.act(a, &log, nowMs: nowMs()) { Haptics.play(.success) }
    }

    private func row(_ i: Int, _ r: StretchLog.Row) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                if r.skill != nil {
                    Text(r.displayName).studio(22, 300, tracking: -0.22).foregroundStyle(theme.ink).lineLimit(1)
                } else {
                    TextField("stretch", text: Binding(get: { log.rows[safe: i]?.name ?? "" }, set: { if log.rows.indices.contains(i) { log.rows[i].name = $0 } }))
                        .font(Inter.font(22, 300)).foregroundStyle(theme.ink)
                }
                Spacer(minLength: 8)
                Button { log.removeRow(i) } label: {
                    Image(systemName: "xmark").font(.system(size: 13, weight: .semibold)).foregroundStyle(theme.ink).frame(width: 32, height: 32)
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
                    box("\(r.sets)", unit: "sets") { editText = "\(r.sets)"; editing = (i, "sets") }
                    box("\(r.value)", unit: r.isReps ? "reps" : "secs") { editText = "\(r.value)"; editing = (i, "value") }
                    Spacer()
                    Button { areaFor = i } label: {
                        HStack(spacing: 8) {
                            Text((log.areaLabel(r.area) ?? "area").uppercased()).studio(11, 500, tracking: 1.1).foregroundStyle(theme.dim)
                            Image(systemName: "chevron.down").font(.system(size: 12, weight: .semibold)).foregroundStyle(theme.ink)
                        }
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
                        .frame(width: 44, height: 44)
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

    private func passButton(_ i: Int, _ sk: JSONObject, _ p: Bool, _ label: String) -> some View {
        let on = sk.bool("passed") == p
        return Button { log.setPassed(i, p) } label: {
            Text(label).studio(13, 500)
                .foregroundStyle(on ? theme.paper : theme.ink)
                .padding(.horizontal, 16).frame(height: 36)
                .background(Capsule().fill(on ? theme.ink : Color.clear))
                .overlay(Capsule().strokeBorder(theme.ink, lineWidth: 1))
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
        }
        .buttonStyle(.studio)
    }
}

import SwiftUI
import AppCore
import Engine
import StoreCore

/* The sleep plan for a flight (AppCore FlightPlan): the sheet from Recover › Sleep › "Flying
   soon?" and the plan's nights under Sleep while it runs. The zones are the phone's own list;
   nothing is looked up anywhere. */

/// Where to (type a city, tap one of the phone's zones) and the day you leave; what the plan
/// would be; Save plan. With a plan on record: its place and day to start from, and Remove plan.
struct FlightSheetView: View {
    @Environment(AppModel.self) private var app
    @State private var typed = ""
    @State private var zone: String? = nil
    @State private var depart = ""
    @State private var loaded = false

    private var home: String { app.day.timeZone.identifier }
    private var day: String { depart.isEmpty ? Day.shift(app.day.today, 1) : depart }

    var body: some View {
        let theme = app.theme
        let usual = app.recoverModel(peek: false).usualBed
        let p = FlightPlan.preview(zone: zone, depart: day, day: app.day, usualBed: usual)
        VStack(alignment: .leading, spacing: 0) {
            place(theme)
            dateRow(theme).padding(.top, 14)
            if !p.figure.isEmpty {
                Text(p.figure).studio(44, 200, tracking: -1.6).foregroundStyle(theme.ink).padding(.top, 20)
                    .accessibilityLabel(p.figure.replacingOccurrences(of: "\u{2212}", with: "minus ").replacingOccurrences(of: " h", with: " hours"))
            }
            Text(p.line).studio(15, 500).foregroundStyle(theme.ink).fixedSize(horizontal: false, vertical: true).padding(.top, p.figure.isEmpty ? 20 : 4)
            HStack(spacing: 8) {
                PillButton(title: "Save plan", theme: theme) { save() }
                    .opacity(p.ok ? 1 : 0.35).disabled(!p.ok)
                    .accessibilityHint(p.ok ? "" : p.line)
                if FlightPlan.stored(app.records) != nil {
                    OutlinePill(title: "Remove plan", theme: theme) {
                        app.write([FlightPlan.remove]); app.sheet = nil; app.showToast("Flight plan removed")
                    }
                }
            }
            .padding(.top, 20)
            Text("Worked out on the phone from its own list of time zones.").studio(12.5, 400).foregroundStyle(theme.dim)
                .fixedSize(horizontal: false, vertical: true).padding(.top, 16)
        }
        .padding(.top, 6)
        .onAppear { load() }
    }

    /// The plan on record, else (for the picture of this sheet) London typed in.
    private func load() {
        guard !loaded else { return }
        loaded = true
        if let s = FlightPlan.stored(app.records), s.depart >= app.day.today {
            zone = s.zone; typed = FlightPlan.city(s.zone); depart = s.depart
        }
        #if DEBUG
        if UserDefaults.standard.string(forKey: "PMScreen") == "flightsheet" { typed = "Lon"; depart = Day.shift(app.day.today, 4) }
        #endif
    }

    private func save() {
        guard let z = zone, FlightPlan.preview(zone: z, depart: day, day: app.day, usualBed: nil).ok else { return }
        app.write([FlightPlan.save(zone: z, depart: day, day: app.day)])
        app.sheet = nil
        app.showToast("Sleep plan made")
    }

    /// The city field, and under it the zones that match what is typed.
    @ViewBuilder private func place(_ theme: Theme) -> some View {
        let picked = zone.map(FlightPlan.city)
        let hits = picked == typed ? [] : FlightPlan.zones(matching: typed, home: home, on: day)
        Text("FLYING TO").studio(11, 500, tracking: 1.32).foregroundStyle(theme.ink).opacity(0.55).padding(.top, 8)
        TextField("", text: $typed, prompt: Text("City").foregroundStyle(theme.ink.opacity(0.45)))
            .font(Inter.font(16, 500)).foregroundStyle(theme.ink)
            .textInputAutocapitalization(.words).autocorrectionDisabled()
            .frame(height: 46)
            .overlay(alignment: .bottom) { Rectangle().fill(theme.line).frame(height: 1) }
            .accessibilityLabel("Flying to, city")
            .onChange(of: typed) { if zone.map(FlightPlan.city) != typed { zone = nil } }
        ForEach(hits) { z in
            Button { zone = z.id; typed = z.city } label: {
                HStack(spacing: 12) {
                    Text(z.city).studio(15, 500)
                    Spacer(minLength: 0)
                    Text(z.sub).studio(12.5, 500).opacity(0.6)
                }
                .foregroundStyle(theme.ink).frame(height: 46).contentShape(Rectangle())
                .overlay(alignment: .bottom) { Rectangle().fill(theme.line).frame(height: 1) }
            }
            .buttonStyle(.studio)
            .accessibilityLabel("\(z.city), \(z.sub.replacingOccurrences(of: "\u{2212}", with: "minus ").replacingOccurrences(of: " h", with: " hours"))")
        }
        if zone == nil, hits.isEmpty, !typed.trimmingCharacters(in: .whitespaces).isEmpty {
            Text("No place by that name. Try the nearest big city.").studio(13, 500).foregroundStyle(theme.ink).padding(.top, 10)
        }
    }

    private static func ymd(_ tz: TimeZone) -> DateFormatter {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX"); f.calendar = Calendar(identifier: .gregorian); f.timeZone = tz; f.dateFormat = "yyyy-MM-dd"
        return f
    }

    /// The day you leave: the system's date picker, today to sixty days out.
    private func dateRow(_ theme: Theme) -> some View {
        let f = Self.ymd(app.day.timeZone)
        let first = f.date(from: app.day.today) ?? Date(), last = first.addingTimeInterval(Double(FlightPlan.maxAheadDays) * 86_400)
        let picked = f.date(from: day) ?? first
        return HStack(spacing: 0) {
            Text("LEAVING").studio(11, 500, tracking: 1.32).foregroundStyle(theme.ink).opacity(0.55)
            Spacer(minLength: 8)
            DatePicker("Leaving", selection: Binding(get: { picked }, set: { depart = f.string(from: $0) }), in: first...last, displayedComponents: .date)
                .labelsHidden().tint(theme.ink).environment(\.timeZone, app.day.timeZone)
        }
        .frame(minHeight: 46)
    }
}

/// The plan's nights under Sleep: the day, its bedtime, and one phrase about light.
struct FlightNightsView: View {
    let theme: Theme
    let plan: FlightPlan
    var body: some View {
        VStack(spacing: 0) {
            ForEach(Array(plan.rows.enumerated()), id: \.offset) { i, n in
                VStack(spacing: 0) {
                    Rule(theme: theme)
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Text(n.label.uppercased()).studio(11, 500, tracking: 0.99).frame(width: 116, alignment: .leading).lineLimit(1).minimumScaleFactor(0.75)
                        Text(n.bed).studio(n.kind == .fly ? 15 : 22, n.kind == .fly ? 500 : 300, tracking: n.kind == .fly ? 0 : -0.6).lineLimit(1).minimumScaleFactor(0.8)
                        Spacer(minLength: 6)
                        Text(n.light).studio(12.5, 500).opacity(0.7).lineLimit(1).minimumScaleFactor(0.8)
                    }
                    .foregroundStyle(theme.ink).frame(height: 50)
                }
                .opacity(i == 0 ? 1 : 0.85)
            }
            Rule(theme: theme)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(plan.spoken)
    }
}

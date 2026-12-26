import SwiftUI
import AppCore

/* Body guide › Swap a lift in your plan (the old app's Exercise library sheet with a target):
   your planned lifts for the next two weeks, then the lifts for the same muscle or a search,
   then Use. AppCore's LiftSwap does the choosing and the write. */
struct LiftSwapView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @State private var target: LiftSwap.Item? = nil
    @State private var query = ""

    var body: some View {
        let theme = app.theme
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text(target.map { "Swap " + $0.name } ?? "Your planned lifts").studio(22, 400).padding(.bottom, 12)
                if let t = target { library(t, theme) } else { planned(theme) }
            }
            .padding(.horizontal, 22).padding(.top, 28).padding(.bottom, 40)
            .foregroundStyle(theme.ink)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(theme.paper.ignoresSafeArea())
        .presentationDetents([.large])
    }

    private static let days = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]
    private func dayLabel(_ d: String) -> String {
        let p = d.split(separator: "-").compactMap { Int($0) }
        guard p.count == 3 else { return d }
        var cal = Calendar(identifier: .gregorian); cal.timeZone = TimeZone(identifier: "UTC")!
        let date = cal.date(from: DateComponents(year: p[0], month: p[1], day: p[2]))!
        return Self.days[cal.component(.weekday, from: date) - 1] + " \(p[2])"
    }

    private func row(_ title: String, _ sub: String, _ button: String, _ theme: Theme, _ tap: @escaping () -> Void) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).studio(16, 500, tracking: -0.3)
                if !sub.isEmpty { Text(sub).studio(13, 400).foregroundStyle(theme.ink.opacity(0.7)) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Button(action: tap) {
                Text(button.uppercased()).studio(11, 500, tracking: 1.4).foregroundStyle(theme.paper)
                    .padding(.horizontal, 14).frame(height: 32).background(Capsule().fill(theme.ink))
                    .padding(.vertical, 6).contentShape(Rectangle()).padding(.vertical, -6)
            }
            .buttonStyle(.studio)
        }
        .padding(.vertical, 10)
        .overlay(alignment: .bottom) { Rectangle().fill(theme.line).frame(height: 1) }
    }

    private func planned(_ theme: Theme) -> some View {
        let items = LiftSwap.upcoming(day: app.day, records: app.records)
        return VStack(alignment: .leading, spacing: 0) {
            Text("Pick a lift to swap.").studio(14, 400).padding(.bottom, 6)
            if items.isEmpty { Text("No lifts planned in the next two weeks.").studio(14, 400) }
            ForEach(items) { it in row(it.name, dayLabel(it.date), "Swap", theme) { target = it; query = "" } }
        }
    }

    private func library(_ t: LiftSwap.Item, _ theme: Theme) -> some View {
        let idx = app.model("liftIndex") { LiftSwap.index(records: $0.records, content: $0.content) }
        let rows = LiftSwap.choices(idx, for: t, query: query, records: app.records, content: app.content)
        return VStack(alignment: .leading, spacing: 0) {
            TextField("", text: $query, prompt: Text("Search exercises").foregroundStyle(theme.ink.opacity(0.5)))
                .font(.custom("Inter", size: 16).weight(.medium)).textInputAutocapitalization(.never).autocorrectionDisabled()
                .frame(height: 44).overlay(alignment: .bottom) { Rectangle().fill(theme.line).frame(height: 1) }
            if query.trimmingCharacters(in: .whitespaces).isEmpty {
                Text("Lifts for the same muscle. Or search.").studio(13, 400).foregroundStyle(theme.ink.opacity(0.7)).padding(.top, 8)
            }
            if rows.isEmpty { Text("Nothing matches.").studio(14, 400).padding(.top, 12) }
            ForEach(rows) { r in
                row(r.name, r.sub, "Use", theme) {
                    if let s = LiftSwap.swap(t, to: r.name, records: app.records, content: app.content) {
                        let before: [RecordWrite] = s.writes.map { w in (key: w.key, value: app.records[w.key]) }
                        app.write(PlanKeep.marking(s.writes))
                        app.showToast(s.say, undo: { [app] in app.write(before) })
                    }
                    dismiss()
                }
            }
        }
    }
}

import SwiftUI
import AppCore
import Engine
import StoreCore

/* Build › Body guide (the old app's s3guide): the list of muscles with the weeks per rotation,
   then a page per muscle: the sub-groups (this week's dark), the exercises for this block's goal
   with their sets, reps and rest, the other goals folded, range of motion and warm-up, sources.
   Words and numbers come from AppCore's BodyGuide (the old app's EXREF). */
struct GuideView: View {
    @Environment(AppModel.self) private var app
    let topInset: CGFloat
    @State private var area: String? = nil
    @State private var query = ""
    @State private var searching = false
    @State private var open: Set<String> = []
    @State private var swapping = false
    /// How to do an exercise from the logging list.
    @State private var howTo: String? = nil

    var body: some View {
        let theme = app.theme
        let g = app.model("guide") { BodyGuide(day: $0.day, records: $0.records, content: $0.content) }
        GeometryReader { geo in
            let top = max(topInset, geo.safeAreaInsets.top)
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    if let a = area { page(g, g.page(a), theme, top) } else { list(g, theme, top) }
                    Spacer(minLength: 40)
                }
                .padding(.top, top)
                .foregroundStyle(theme.ink)
            }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.interactively)
            .ignoresSafeArea(edges: .top)
            .overlay(alignment: .top) { StatusBarStrip(color: theme.band(.build), height: top).ignoresSafeArea(edges: .top) }
        }
        .background(theme.paper.ignoresSafeArea())
        // From a muscle on Progress: straight to its page.
        .onAppear {
            if let a = app.guideArea, g.areas.contains(where: { $0.area == a }) { area = a }
            app.guideArea = nil
        }
        .toastsOver(app)
        .sheet(isPresented: Binding(get: { howTo != nil }, set: { if !$0 { howTo = nil } })) {
            HowToSheet(name: howTo ?? "") { howTo = nil }.environment(app)
        }
        .swipeBack { if area != nil { area = nil } else { app.buildPage = nil } }
    }

    /// The rows' dividers: the same weight in both themes.
    private func sep(_ theme: Theme) -> Color { theme.line }

    /// The pushed-page header every page has (BigPage): back, the mark, the big light title, a line under it.
    private func head(_ title: String, _ sub: String?, _ page: Theme, _ inset: CGFloat, back: @escaping () -> Void) -> some View {
        let theme = page.on(.build)
        return VStack(alignment: .leading, spacing: 0) {
            BigPageTop(theme: theme, back: back)
            BigPageTitle(theme: theme, title: title)
            if let sub, !sub.isEmpty {
                Text(sub).studio(14, 500).foregroundStyle(theme.ink).padding(.horizontal, gutter).padding(.top, 6).fixedSize(horizontal: false, vertical: true)
            }
        }
        .bandTop(page.band(.build), paper: page.paper, inset: inset)
        .padding(.bottom, 40)
    }

    // MARK: list

    private func list(_ g: BodyGuide, _ theme: Theme, _ inset: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            head("Body guide", "Every muscle, and how to train it.", theme, inset) { app.buildPage = nil }
            HStack(spacing: 14) {
                MagnifierIcon().stroke(theme.ink, style: StrokeStyle(lineWidth: 1.6, lineCap: .round)).frame(width: 16, height: 16)
                TextField("", text: $query, prompt: Text("Search exercises").foregroundStyle(theme.ink))
                    .font(.custom("Inter", size: 16).weight(.medium)).foregroundStyle(theme.ink)
                    .textInputAutocapitalization(.never).autocorrectionDisabled()
            }
            .frame(height: 46)
            .overlay(alignment: .bottom) { Rectangle().fill(theme.line).frame(height: 1) }
            .padding(.horizontal, gutter).padding(.top, 8)
            // The old app's Exercise library: Swap a lift in your plan (swapPlannedLift).
            Button { swapping = true } label: {
                HStack {
                    Text("Swap a lift in your plan").studio(15, 500)
                    Spacer()
                    RowChevron(theme: theme)
                }
                .frame(height: 46).contentShape(Rectangle())
            }
            .buttonStyle(.studio)
            .overlay(alignment: .bottom) { Rectangle().fill(theme.line).frame(height: 1) }
            .padding(.horizontal, gutter)
            .sheet(isPresented: $swapping) { LiftSwapView().environment(app) }
            if !query.trimmingCharacters(in: .whitespaces).isEmpty {
                results(g, theme)
            } else {
                VStack(alignment: .leading, spacing: 12) {
                    Text("Rotate sub-groups every").studio(14, 500)
                    HStack(spacing: 6) {
                        ForEach(1...4, id: \.self) { n in
                            let on = n == g.rotationWeeks
                            Button { app.write([BodyGuide.setRotation(n)]) } label: {
                                ChipLabel(label: n == 1 ? "1 wk" : "\(n) wks", on: on, theme: theme, pad: 12)
                            }
                            .buttonStyle(.studio)
                        }
                    }
                }
                .padding(.horizontal, gutter).padding(.top, 25).padding(.bottom, 24)
                Rectangle().fill(theme.line).frame(height: 1).padding(.horizontal, gutter)
                ForEach(Array(g.areas.enumerated()), id: \.element.area) { i, r in
                    Button { area = r.area; open = [] } label: {
                        HStack(spacing: 12) {
                            VStack(alignment: .leading, spacing: 0) {
                                Text(r.name).studio(16, 500, tracking: -0.3)
                                // The "·" goes to the next line with the word after it, never left hanging.
                                Text(r.sub.replacingOccurrences(of: " \u{00B7} ", with: " \u{00B7}\u{00A0}")).studio(14, 500).fixedSize(horizontal: false, vertical: true)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            RowChevron(theme: theme)
                        }
                        .padding(.vertical, 13).frame(minHeight: 63)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.studio)
                    .overlay(alignment: .bottom) { Rectangle().fill(sep(theme)).frame(height: i == g.areas.count - 1 ? 0 : 1) }
                    .padding(.horizontal, gutter)
                }
            }
        }
    }

    private func results(_ g: BodyGuide, _ theme: Theme) -> some View {
        let hits = g.search(query)
        let shown = Set(hits.map { $0.name.lowercased() })
        let extra = app.content.catalog.items.filter { !shown.contains($0.name.lowercased()) && ExerciseCatalog.matches(([$0.name] + $0.aliases).joined(separator: " "), query) }.prefix(30)
        return VStack(alignment: .leading, spacing: 0) {
            if hits.isEmpty && extra.isEmpty {
                Text("Nothing matches.").studio(14, 500).padding(.horizontal, gutter).padding(.top, 20)
            }
            ForEach(Array(hits.enumerated()), id: \.offset) { _, h in
                Button { area = h.area; open = [h.name]; query = "" } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(h.name).studio(16, 500, tracking: -0.3)
                        Text(h.areaName).studio(14, 500)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, 12).contentShape(Rectangle())
                }
                .buttonStyle(.studio)
                .overlay(alignment: .bottom) { Rectangle().fill(sep(theme)).frame(height: 1) }
                .padding(.horizontal, gutter)
            }
            // The ones we have for logging only: a tap opens how to do it.
            ForEach(Array(extra), id: \.name) { x in
                Button { howTo = x.name } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(x.name).studio(16, 500, tracking: -0.3)
                        Text((app.content.planConstants["BODY_AREAS"][x.area].str ?? "") + " \u{00B7} How to").studio(14, 500)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, 12).contentShape(Rectangle())
                }
                .buttonStyle(.studio)
                .overlay(alignment: .bottom) { Rectangle().fill(sep(theme)).frame(height: 1) }
                .padding(.horizontal, gutter)
            }
        }
    }

    // MARK: one muscle

    private func page(_ g: BodyGuide, _ p: BodyGuide.AreaPage, _ theme: Theme, _ inset: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            head(p.title, p.subtitle, theme, inset) { area = nil }
            Text("Sets a week are for the whole muscle, not each exercise. Tap an exercise for more.")
                .studio(13, 500).opacity(0.75).fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, gutter).padding(.top, 14)
            if !p.subs.isEmpty {
                ChipFlow(spacing: 6) {
                    ForEach(p.subs, id: \.self) { s in
                        let now = s == p.turn
                        Text(s).studio(13, 500).foregroundStyle(now ? theme.paper : theme.ink)
                            .padding(.horizontal, 12).frame(height: 30)
                            .background(Capsule().fill(now ? theme.ink : Color.clear))
                            .overlay(Capsule().stroke(now ? Color.clear : theme.ink.opacity(0.4), lineWidth: 1))
                    }
                }
                .padding(.horizontal, gutter).padding(.top, 12)
            }
            ForEach(p.groups.filter(\.current), id: \.goal) { gr in goal(g, gr, theme) }
            let others = p.groups.filter { !$0.current }
            if !others.isEmpty {
                fold("Other goals", theme) { ForEach(others, id: \.goal) { gr in goal(g, gr, theme) } }
            }
            if !p.notes.isEmpty || !p.drills.isEmpty {
                h3("Range of motion, mobility and warm-up")
                card(theme) {
                    VStack(alignment: .leading, spacing: 9) {
                        ForEach(Array(p.notes.enumerated()), id: \.offset) { _, n in
                            Text(n.title).studio(16, 500, tracking: -0.3)
                            ForEach(Array(n.lines.enumerated()), id: \.offset) { i, l in
                                Text(l).studio(14, 400).opacity(i == 3 ? 0.7 : 1).fixedSize(horizontal: false, vertical: true)
                            }
                        }
                        ForEach(Array(p.drills.enumerated()), id: \.offset) { _, d in
                            VStack(alignment: .leading, spacing: 2) {
                                Text(d.name).studio(16, 500, tracking: -0.3)
                                Text(d.text).studio(14, 400).fixedSize(horizontal: false, vertical: true)
                            }
                        }
                        if let gen = p.general { Text(gen).studio(14, 400).opacity(0.7).fixedSize(horizontal: false, vertical: true) }
                    }
                    .padding(.horizontal, 16).padding(.vertical, 12)
                }
            }
            if !p.sources.isEmpty {
                fold("Sources", theme) {
                    card(theme) {
                        VStack(alignment: .leading, spacing: 9) {
                            ForEach(Array(p.sources.enumerated()), id: \.offset) { _, s in
                                Text(s).studio(12, 400).fixedSize(horizontal: false, vertical: true)
                            }
                        }
                        .padding(.horizontal, 16).padding(.vertical, 12)
                    }
                }
            }
        }
    }

    private func h3(_ t: String) -> some View {
        Text(t).studio(18, 500, tracking: -0.4).padding(.horizontal, gutter).padding(.top, 22).padding(.bottom, 8)
    }

    private func card<C: View>(_ theme: Theme, @ViewBuilder _ c: () -> C) -> some View {
        c().frame(maxWidth: .infinity, alignment: .leading)
            .overlay(RoundedRectangle(cornerRadius: 18).stroke(theme.ink.opacity(0.25), lineWidth: 1))
            .padding(.horizontal, gutter)
    }

    private func fold<C: View>(_ t: String, _ theme: Theme, @ViewBuilder _ c: () -> C) -> some View {
        let key = "fold:" + t
        let on = open.contains(key)
        return VStack(alignment: .leading, spacing: 0) {
            DisclosureRow(theme: theme, title: t, open: on) { if on { open.remove(key) } else { open.insert(key) } }
                .padding(.horizontal, gutter).frame(minHeight: 52)
                .padding(.top, 14)
            if on { c() }
        }
    }

    private func goal(_ g: BodyGuide, _ gr: BodyGuide.GoalGroup, _ theme: Theme) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            h3(gr.title)
            card(theme) {
                VStack(spacing: 0) {
                    ForEach(Array(gr.exercises.enumerated()), id: \.offset) { i, e in
                        let key = gr.goal + ":" + e.name
                        let on = open.contains(key) || open.contains(e.name)
                        VStack(alignment: .leading, spacing: 3) {
                            HStack(alignment: .firstTextBaseline) {
                                Text(e.name).studio(16, 500, tracking: -0.3)
                                Spacer()
                                if let id = e.libId {
                                    let pinned = g.pinned.contains(id)
                                    Button { app.write([g.togglePin(id, records: app.records)]) } label: {
                                        Text(pinned ? "Pinned" : "Pin").studio(12, 500)
                                            .foregroundStyle(pinned ? theme.paper : theme.ink)
                                            .padding(.horizontal, 10).frame(height: 26)
                                            .background(Capsule().fill(pinned ? theme.ink : Color.clear))
                                            .overlay(Capsule().stroke(pinned ? Color.clear : theme.ink.opacity(0.4), lineWidth: 1))
                                            .tapArea(9)
                                    }
                                    .buttonStyle(.studio)
                                }
                            }
                            Text(e.meta).studio(13, 500).opacity(0.75).fixedSize(horizontal: false, vertical: true)
                            if !e.rx.isEmpty { Text(e.rx).studio(13, 500).fixedSize(horizontal: false, vertical: true) }
                            if on {
                                Text("How well research backs it: " + e.grade).studio(13, 400).padding(.top, 6)
                                if !e.note.isEmpty { Text(e.note).studio(13, 400).fixedSize(horizontal: false, vertical: true) }
                            }
                        }
                        .padding(.horizontal, 16).padding(.vertical, 12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(Rectangle())
                        .onTapGesture { if on { open.remove(key); open.remove(e.name) } else { open.insert(key) } }
                        .accessibilityElement(children: .combine)
                        .accessibilityAddTraits(.isButton)
                        .accessibilityHint(on ? "Shows less" : "Shows how well research backs it")
                        .overlay(alignment: .top) { Rectangle().fill(theme.ink.opacity(0.12)).frame(height: i == 0 ? 0 : 1) }
                    }
                }
            }
        }
    }
}

struct MagnifierIcon: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        let s = r.width / 24
        p.addEllipse(in: CGRect(x: r.minX + 4.5 * s, y: r.minY + 4.5 * s, width: 13 * s, height: 13 * s))
        p.move(to: CGPoint(x: r.minX + 16 * s, y: r.minY + 16 * s))
        p.addLine(to: CGPoint(x: r.minX + 20.5 * s, y: r.minY + 20.5 * s))
        return p
    }
}

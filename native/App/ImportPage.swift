import SwiftUI
import UniformTypeIdentifiers
import AppCore
import Engine

/* Settings › Backup & data › Bring your history: the file Hevy or Strong exports, read on this phone (AppCore
   HistoryImport). One card says what is in it, a lift it isn't sure of can be matched, and one button brings the
   sessions in. */
struct ImportPage: View {
    @Environment(AppModel.self) private var app
    let topInset: CGFloat
    let back: () -> Void
    @State private var choosing = false
    @State private var busy = false
    @State private var found: HistoryImport? = nil
    @State private var fault = ""
    @State private var listing = MotionShots.screen == "bringlist"
    @State private var askOut = false
    /// The name in the file being matched.
    @State private var typed: String? = nil

    var body: some View {
        let theme = app.theme
        BigPage(theme: theme, band: settingsBand, title: "Bring your history", topInset: topInset, back: back) {
            VStack(alignment: .leading, spacing: 0) {
                Text("From Hevy or Strong.").studio(20, 400, tracking: -0.4)
                Text("Export your data from that app\u{2019}s settings, save the file, then choose it here. The file is read on this phone, and its sessions are then kept like any you log.")
                    .studio(15, 400).lineSpacing(2).fixedSize(horizontal: false, vertical: true).padding(.top, 8)
                if let h = found { result(h, theme) } else {
                    PillButton(title: "Choose the file", theme: theme, size: .wide) { choosing = true }.padding(.top, 24)
                }
                if found == nil, let b = brought {
                    ChevronRow(theme: theme, title: b.title, sub: b.line, height: 73, subSize: 13.5, subOpacity: 0.8) { askOut = true }.padding(.top, 34)
                    Rule(theme: theme)
                }
                if !fault.isEmpty { Text(fault).studio(15, 500).fixedSize(horizontal: false, vertical: true).padding(.top, 16) }
            }
            .foregroundStyle(theme.ink)
            .padding(.horizontal, gutter).padding(.top, 48).padding(.bottom, 40)
        }
        .overlay { if busy { BusyOverlay(text: "Reading\u{2026}", theme: theme) } }
        .overlay {
            if let t = typed {
                ZStack(alignment: .bottom) {
                    SheetScrim { typed = nil }
                    PickListSheet(title: "Which lift?", lead: lead(t), items: lifts(t), search: true,
                                  pick: { if $0.id == Self.own { found?.keepName(t) } else { found?.match(t, to: $0.title) }; typed = nil },
                                  close: { typed = nil }, using: true)
                        .transition(.move(edge: .bottom))
                }
            }
        }
        .confirmationDialog(brought?.ask ?? "", isPresented: $askOut, titleVisibility: .visible) {
            Button("Take them out", role: .destructive) { takeOut() }
            Button("Cancel", role: .cancel) {}
        } message: { Text(brought?.why ?? "") }
        .fileImporter(isPresented: $choosing, allowedContentTypes: [.commaSeparatedText, .plainText, .text]) { r in
            choosing = false
            if case .success(let u) = r { read(u) }
        }
        .onAppear {
            guard ["bringhistory", "bringlist"].contains(MotionShots.screen ?? ""), found == nil else { return }
            found = try? HistoryImport(HistoryImport.demo(day: app.day), day: app.day, records: app.records, content: app.content)
        }
    }

    @ViewBuilder private func result(_ h: HistoryImport, _ theme: Theme) -> some View {
        let c = theme.lit
        VStack(alignment: .leading, spacing: 0) {
            Text(h.source.rawValue.uppercased()).studio(11, 500, tracking: 0.99)
            Text(h.headline).studio(40, 300, tracking: -1.4).lineLimit(1).minimumScaleFactor(0.7).padding(.top, 12)
                .accessibilityIdentifier("import-count")
            Text(h.span(today: app.day.today, app.day))
                .studio(16, 400).lineSpacing(3).fixedSize(horizontal: false, vertical: true).padding(.top, 10)
        }
        .foregroundStyle(c.words)
        .padding(18).frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(c.ground).aboveLines(corner: 22))
        .accessibilityElement(children: .combine)
        .padding(.top, 24)
        if h.count > 0 {
            PillButton(title: h.count == 1 ? "Bring it in" : "Bring them in", theme: theme, size: .wide) { save(h) }.padding(.top, 14)
            let left = h.unmatched.count
            // Every lift and what it goes under here, the ones it isn't sure of first; a tap changes one.
            ChevronRow(theme: theme, title: h.matchTitle, sub: left == 0 ? "See what each one goes under" : "\(left) \(left == 1 ? "keeps its" : "keep their") own name unless you match \(left == 1 ? "it" : "them")",
                       height: 73, subSize: 13.5, subOpacity: 0.8) { withAnimation(Motion.collapse.animation) { listing.toggle() } }
                .padding(.top, 10)
            if listing {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(h.matches, id: \.typed) { x in
                        Button { Haptics.play(.tap); withAnimation(Motion.collapse.animation) { typed = x.typed } } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(x.typed).studio(15, 400)
                                    if !x.sub.isEmpty { Text(x.sub).studio(13, 400).foregroundStyle(theme.dim) }
                                }
                                .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                                Spacer(minLength: 8)
                                RowChevron(theme: theme)
                            }
                            .foregroundStyle(theme.ink).padding(.leading, 14).padding(.vertical, 8).frame(minHeight: 52).contentShape(Rectangle())
                        }
                        .buttonStyle(.studio)
                        .accessibilityLabel(x.sub.isEmpty ? x.typed : "\(x.typed), \(x.sub)")
                        .accessibilityHint("Changes the lift")
                    }
                }
                Rule(theme: theme)
            }
            if h.unitGuessed {
                Text("The file doesn\u{2019}t say kg or lb. Its weights are read as \(app.units.w), as in Settings \u{203A} Display.")
                    .studio(13.5, 400).fixedSize(horizontal: false, vertical: true).padding(.top, 16)
            }
            if let l = h.leftOut { Text(l).studio(13.5, 400).fixedSize(horizontal: false, vertical: true).padding(.top, 12) }
            Text("Your bests and starting weights come from these.").studio(13.5, 400).fixedSize(horizontal: false, vertical: true).padding(.top, 12)
        }
        Button { choosing = true } label: { LinkLabel("Choose another file") }.buttonStyle(.studio).padding(.top, 18)
    }

    /// What an earlier import left here.
    private var brought: HistoryImport.Brought? { app.model("brought") { HistoryImport.brought($0.records) } }
    private func takeOut() {
        guard let o = brought?.out(records: app.records) else { return }
        app.write(o.writes)
        Haptics.play(.thud)
        app.showToast(o.message, undo: { [app] in app.write(o.undo); app.showToast("Put back") }, long: true)
    }
    private static let own = "own name"
    private func lead(_ t: String) -> String { "\u{201C}\(t)\u{201D} will be remembered." }
    /// Every lift, the nearest first.
    private func lifts(_ t: String) -> [PickListSheet.Item] {
        let all = LogSheet(Today(day: app.day, records: app.records, content: app.content)).liftNames
        let near = found?.near[t]
        let mine = found?.matched[t] == nil ? [] : [PickListSheet.Item(id: Self.own, title: "Keep its own name", sub: "Not matched to a lift")]
        return mine + (near.map { [$0] } ?? []).map { PickListSheet.Item(id: $0, title: $0, sub: "Nearest") }
            + all.filter { $0 != near }.map { PickListSheet.Item(id: $0, title: $0, sub: "") }
    }

    private func read(_ u: URL) {
        guard !SampleData.isOn(app.records) else { fault = "Clear the sample data first"; return }
        fault = ""; found = nil; listing = false; busy = true
        Task { @MainActor in
            // The busy card first: a long history takes a moment.
            try? await Task.sleep(for: .milliseconds(80))
            defer { busy = false }
            let ok = u.startAccessingSecurityScopedResource()
            defer { if ok { u.stopAccessingSecurityScopedResource() } }
            let size = (try? u.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0
            guard size < 30_000_000 else { fault = "That file is too big to be a training history"; return }
            guard let d = try? Data(contentsOf: u), let s = String(data: d, encoding: .utf8) ?? String(data: d, encoding: .isoLatin1) else { fault = "That file could not be read"; return }
            do { found = try HistoryImport(s, day: app.day, records: app.records, content: app.content) }
            catch { fault = (error as? HistoryImport.Fault)?.words ?? "That file could not be read" }
        }
    }
    private func save(_ h: HistoryImport) {
        guard !busy else { return }
        guard !SampleData.isOn(app.records) else { fault = "Clear the sample data first"; return }
        busy = true
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(80))
            let o = h.save(day: app.day, records: app.records, content: app.content)
            busy = false
            guard !o.isError else { fault = "Nothing in that file could be brought in"; return }
            app.write(o.writes)
            Haptics.play(.thud)
            let undo = o.undo
            app.showToast(o.message, undo: { [app] in app.write(undo); app.showToast("Taken out again") })
            back()
        }
    }
}

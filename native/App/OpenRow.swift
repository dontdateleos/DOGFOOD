import SwiftUI
import AppCore

/* THE ROWS UNDER A FIRST SCREEN (Recover, Fuel, and today's Charge): a name, one quiet line, a value at the right
   and a chevron, a thin rule under each, straight on the page. A tap opens the row where it is, one at a time;
   a row that only leads somewhere goes there. The words are AppCore's PageRow. */

/// Brings an opened row back into view, by its key.
private struct OpenRowScrollKey: EnvironmentKey { static let defaultValue: @MainActor (String) -> Void = { _ in } }
extension EnvironmentValues {
    var openRowScroll: @MainActor (String) -> Void { get { self[OpenRowScrollKey.self] } set { self[OpenRowScrollKey.self] = newValue } }
}

/// Where a row's top goes when it has to be brought into view: clear of the clock.
enum OpenRowPlace {
    static let anchor = UnitPoint(x: 0.5, y: 0.13)
    static func id(_ key: String) -> String { "row-" + key }
}

extension View {
    /// Round the scroll view the rows stand in.
    func openRows(_ proxy: ScrollViewProxy, reduce: Bool) -> some View {
        environment(\.openRowScroll) { key in
            Task { @MainActor in
                // Once the rows have their new heights.
                try? await Task.sleep(for: .milliseconds(60))
                withAnimation(reduce ? nil : .easeInOut(duration: 0.35)) { proxy.scrollTo(OpenRowPlace.id(key), anchor: OpenRowPlace.anchor) }
            }
        }
    }
}

/// A row's top on the screen, kept out of the drawing so a scroll redraws nothing.
private final class RowPlace { var y: CGFloat = 0 }

struct OpenRow<Content: View>: View {
    @Environment(\.accessibilityReduceMotion) private var reduce
    @Environment(\.dynamicTypeSize) private var textSize
    @Environment(\.openRowScroll) private var scroll
    let theme: Theme
    let row: PageRow
    /// The key of the one that is open.
    @Binding var open: String?
    /// What VoiceOver says a tap does, where the row leads somewhere.
    let hint: String
    /// Where a row that leads somewhere goes.
    let go: () -> Void
    @ViewBuilder let content: () -> Content
    @State private var place = RowPlace()

    init(theme: Theme, row: PageRow, open: Binding<String?>, hint: String = "", go: @escaping () -> Void = {}, @ViewBuilder content: @escaping () -> Content) {
        self.theme = theme; self.row = row; self._open = open; self.hint = hint; self.go = go; self.content = content
    }

    private var isOpen: Bool { !row.goes && open == row.key }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Color.clear.frame(height: 1).id(OpenRowPlace.id(row.key))
            Button { tap() } label: { head }
                .buttonStyle(.studio)
                .accessibilityElement(children: .ignore)
                .accessibilityAddTraits(.isButton)
                .accessibilityLabel(voice(row.title, row.line, row.value))
                .accessibilityValue(row.goes ? "" : isOpen ? "Open" : "Closed")
                .accessibilityHint(row.goes ? hint : "")
                .accessibilityIdentifier(OpenRowPlace.id(row.key))
            if isOpen {
                content().padding(.top, 4).padding(.bottom, 24)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .transition(.opacity)
            }
            Rectangle().fill(theme.ink.opacity(0.16)).frame(height: 1)
        }
        .foregroundStyle(theme.ink)
        .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).minY } action: { place.y = $0 }
    }

    private var head: some View {
        // Larger text: the value goes under the line, where it has the width.
        let big = textSize > .xLarge
        return HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(row.title).studio(18, 500, tracking: -0.2).fixedSize(horizontal: false, vertical: true)
                if !row.line.isEmpty { Text(row.line).studio(13, 500).foregroundStyle(theme.dim).fixedSize(horizontal: false, vertical: true) }
                if big, !row.value.isEmpty { Text(row.value).studio(14.5, 500).opacity(0.8) }
            }
            .multilineTextAlignment(.leading)
            .layoutPriority(1)
            Spacer(minLength: 4)
            if !big, !row.value.isEmpty {
                Text(row.value).studio(14.5, 500).opacity(0.8).lineLimit(2).minimumScaleFactor(0.8).multilineTextAlignment(.trailing)
            }
            BackChevron().stroke(theme.ink, style: StrokeStyle(lineWidth: 1.8, lineCap: .round, lineJoin: .round))
                .frame(width: 18, height: 18).rotationEffect(.degrees(isOpen ? 270 : 180))
        }
        .padding(.vertical, 16).frame(minHeight: 62).contentShape(Rectangle())
    }

    private func tap() {
        guard !row.goes else { go(); return }
        let was = open, opening = was != row.key, low = place.y > UIScreen.main.bounds.height * 0.45
        withAnimation(reduce ? nil : Motion.collapse.animation) { open = opening ? row.key : nil }
        // Another one closing over it, or little room under it: it comes up, so what opened is seen.
        if opening, was != nil || low { scroll(row.key) }
    }
}

extension OpenRow where Content == EmptyView {
    /// A row that leads somewhere.
    init(theme: Theme, row: PageRow, hint: String, go: @escaping () -> Void) {
        self.init(theme: theme, row: row, open: .constant(nil), hint: hint, go: go, content: { EmptyView() })
    }
}

/// A small row inside an open one: what it is, a word or two, and where it leads.
struct SubRow: View {
    let theme: Theme
    let title: String
    var value = ""
    let tap: () -> Void
    var body: some View {
        Button(action: tap) {
            HStack(spacing: 10) {
                Text(title).studio(15, 500).multilineTextAlignment(.leading)
                Spacer(minLength: 8)
                Text(value).studio(13, 500).foregroundStyle(theme.dim).lineLimit(2).minimumScaleFactor(0.8).multilineTextAlignment(.trailing)
                BackChevron().stroke(theme.ink.opacity(0.7), style: StrokeStyle(lineWidth: 1.8, lineCap: .round, lineJoin: .round))
                    .frame(width: 15, height: 15).rotationEffect(.degrees(180))
            }
            .foregroundStyle(theme.ink).padding(.vertical, 6).frame(minHeight: 48).contentShape(Rectangle())
        }
        .buttonStyle(.studio)
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel(voice(title, value))
    }
}

/// Today's Charge as one bar split by share, a small name and number under each piece (AppCore ChargeStory).
struct ChargeSplit: View {
    let story: ChargeStory
    let theme: Theme
    private static let shades: [Double] = [0.95, 0.62, 0.42]
    var body: some View {
        let ps = story.pieces
        GeometryReader { g in
            let w = story.widths(Double(g.size.width))
            HStack(alignment: .top, spacing: CGFloat(ChargeStory.gap)) {
                ForEach(Array(ps.enumerated()), id: \.offset) { i, p in
                    VStack(alignment: .leading, spacing: 9) {
                        RoundedRectangle(cornerRadius: 10, style: .continuous).fill(theme.ink.opacity(i < Self.shades.count ? Self.shades[i] : 0.24)).frame(height: 44)
                        Text(p.label).studio(12, 500).opacity(0.8).lineLimit(1).minimumScaleFactor(0.8)
                    }
                    .frame(width: i < w.count ? CGFloat(w[i]) : 0, alignment: .leading)
                }
            }
        }
        .frame(height: 70)
        .foregroundStyle(theme.ink)
        // Measured to the point: it stays at the default text size (the sentence and VoiceOver say it).
        .dynamicTypeSize(.large)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(story.spokenBar)
    }
}

extension AppModel {
    /// Where a line on Recover or the Charge page leads.
    func follow(_ l: RecoverScreen.Link) {
        sheet = nil
        switch l {
        case .sleep:
            if tab != .recover { switchTab(.recover) }
            recoverTonight += 1
        case .water: sheet = .water
        case .train: switchTab(.train)
        case .mobility: trainType = "mobility"; switchTab(.train)
        case .injuryCheck: trainSheet = .injuryCheck
        case .injuryLog: trainSheet = .injuryLog
        }
    }
}

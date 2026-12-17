import SwiftUI
import AppCore

/* TAP A BAR, SEE THE DAY (the web's stBars hit rects and .s3-bars .bc): a tap on a bar shows its
   figure and when, in a small ink pill over the bar (12 pt, 7 by 11 padding), with a tick. It
   fades in and out over 150 ms and goes after 2.6 s, or when another bar is tapped. The pill's
   centre keeps 48 pt inside the bars' edges, as the web keeps it 70 px inside the screen. */

private struct BarTipWidthKey: EnvironmentKey { static let defaultValue: CGFloat = 346 }
extension EnvironmentValues {
    /// The width of the bars' row, for keeping a tip on screen.
    var barTipWidth: CGFloat {
        get { self[BarTipWidthKey.self] }
        set { self[BarTipWidthKey.self] = newValue }
    }
}

/// The row of bars the tips are placed in.
private struct BarTipSpace: ViewModifier {
    @State private var width: CGFloat = 346
    func body(content: Content) -> some View {
        content
            .coordinateSpace(name: "barTips")
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
            .environment(\.barTipWidth, width)
    }
}

/// One bar (its whole column takes the tap). `dip`: how far below the column's top the pill's
/// bottom sits (the web puts it at the bar's top plus min(bar, 40) - 4).
private struct BarTip: ViewModifier {
    @Environment(AppModel.self) private var app
    @Environment(\.barTipWidth) private var width
    let text: String
    let index: Int
    @Binding var selected: Int?
    let dip: CGFloat
    @State private var midX: CGFloat = 0
    @State private var token = 0

    func body(content: Content) -> some View {
        let on = selected == index
        let theme = app.theme
        let shift = min(width - 48, max(48, midX)) - midX
        content
            .contentShape(Rectangle())
            .onTapGesture {
                Haptics.play(.tick)
                withAnimation(.easeOut(duration: 0.15)) { selected = index }
                token += 1
                let mine = token
                Task { @MainActor in
                    try? await Task.sleep(for: .milliseconds(2600))
                    if token == mine, selected == index { withAnimation(.easeOut(duration: 0.15)) { selected = nil } }
                }
            }
            .onGeometryChange(for: CGFloat.self) { $0.frame(in: .named("barTips")).midX } action: { midX = $0 }
            .overlay(alignment: .top) {
                Text(text).font(Inter.font(12, 400)).foregroundStyle(theme.paper)
                    .padding(.horizontal, 11).padding(.vertical, 7)
                    .background(Capsule().fill(theme.ink))
                    .fixedSize()
                    .alignmentGuide(.top) { d in d[.bottom] - dip }
                    .offset(x: shift)
                    .opacity(on ? 1 : 0)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
            .zIndex(on ? 1 : 0)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(text)
            .accessibilityAddTraits(.isButton)
    }
}

extension View {
    /// The row the bars sit in.
    func barTipSpace() -> some View { modifier(BarTipSpace()) }
    /// A bar's column: tap it to see `text` over the bar.
    func barTip(_ text: String, index: Int, selected: Binding<Int?>, dip: CGFloat) -> some View {
        modifier(BarTip(text: text, index: index, selected: selected, dip: dip))
    }
}

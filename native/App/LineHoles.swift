import SwiftUI

/* SOLID BUTTONS SIT ABOVE THE CONTOUR LINES. The lines are one layer over every page, so a filled
   button tells this register where it is on screen, and the layer leaves that shape out. The name and
   the big figures at the top of a tab do the same, letter by letter, so no line runs through them.
   Only the mask reads the register: a scroll redraws nothing else. */

/// Words drawn over the lines: UPTEMPO with its mark, or a tab's figure as BandHero sets it.
enum LineWords: Equatable {
    case logo
    case figure(String, beside: String?)
    case title(String)
    @MainActor @ViewBuilder var view: some View {
        switch self {
        case .logo: UptempoLogo()
        case .figure(let f, let b): BandFigure(figure: f, beside: b, still: true)
        case .title(let t): BandTitle(text: t)
        }
    }
}

@MainActor @Observable
final class LineHoles {
    static let shared = LineHoles()
    /// A shape's frame and its corners (nil: a pill), or the words in that frame.
    struct Hole: Equatable { var frame: CGRect, corner: CGFloat?, words: LineWords? = nil, type: DynamicTypeSize = .large }
    private(set) var frames: [UUID: Hole] = [:]
    func set(_ id: UUID, _ r: CGRect?, corner: CGFloat? = nil, words: LineWords? = nil, type: DynamicTypeSize = .large) {
        let h: Hole? = r.map { Hole(frame: $0, corner: corner, words: words, type: type) }
        if frames[id] != h { frames[id] = h }
    }
}

private struct AboveLines: ViewModifier {
    let corner: CGFloat?
    let words: LineWords?
    @Environment(\.dynamicTypeSize) private var type
    /// A page kept built but out of sight has no buttons on screen.
    @Environment(\.tabHidden) private var hidden
    @State private var id = UUID()
    @State private var frame: CGRect = .zero
    func body(content: Content) -> some View {
        content
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { r in
                frame = r
                if !hidden { tell(r) }
            }
            .onChange(of: hidden) { tell(hidden ? nil : frame) }
            .onChange(of: words) { if !hidden { tell(frame) } }
            .onDisappear { LineHoles.shared.set(id, nil) }
    }
    private func tell(_ r: CGRect?) { LineHoles.shared.set(id, r, corner: corner, words: words, type: type) }
}

/// Everywhere but the filled buttons and the big words. `top`: under the bar a scrolled tab keeps, which covers them.
struct LineMask: View {
    let top: CGFloat
    var body: some View {
        GeometryReader { geo in
            let o = geo.frame(in: .global).origin
            let holes = LineHoles.shared.frames
            Path { p in
                p.addRect(CGRect(x: -200, y: -200, width: geo.size.width + 400, height: geo.size.height + 400))
                for hole in holes.values where hole.words == nil && hole.frame.maxY > top && hole.frame.width > 0 {
                    let f = hole.frame
                    let r = CGRect(x: f.minX, y: max(f.minY, top), width: f.width, height: f.maxY - max(f.minY, top))
                    let c = min(hole.corner ?? .infinity, min(r.width, r.height) / 2)
                    p.addRoundedRect(in: r.offsetBy(dx: -o.x, dy: -o.y), cornerSize: CGSize(width: c, height: c))
                }
            }
            .fill(style: FillStyle(eoFill: true))
            .overlay(alignment: .topLeading) {
                ZStack(alignment: .topLeading) {
                    Color.clear
                    ForEach(holes.keys.filter { holes[$0]?.words != nil }, id: \.self) { id in
                        if let h = holes[id], let w = h.words, h.frame.maxY > top {
                            w.view.foregroundStyle(.black).dynamicTypeSize(h.type)
                                .frame(width: h.frame.width, height: h.frame.height)
                                .offset(x: h.frame.minX - o.x, y: h.frame.minY - o.y)
                        }
                    }
                }
                // Under the bar a scrolled tab keeps, the words are covered.
                .mask(alignment: .top) { Rectangle().padding(.top, max(0, top - o.y)) }
                .blendMode(.destinationOut)
            }
            .compositingGroup()
        }
        .ignoresSafeArea()
    }
}

extension View {
    /// This filled shape hides the contour lines behind it.
    func aboveLines(corner: CGFloat? = nil) -> some View { modifier(AboveLines(corner: corner, words: nil)) }
    /// No contour line runs through these words. On the words themselves, as `LineWords` draws them.
    func aboveLines(words: LineWords) -> some View { modifier(AboveLines(corner: nil, words: words)) }
}

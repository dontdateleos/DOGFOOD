import SwiftUI

/* SOLID BUTTONS SIT ABOVE THE CONTOUR LINES. The lines are one layer over every page, so a filled
   button tells this register where it is on screen, and the layer leaves that shape out.
   Only the mask reads the register: a scroll redraws nothing else. */

@MainActor @Observable
final class LineHoles {
    static let shared = LineHoles()
    /// A shape's frame and its corners (nil: a pill).
    struct Hole: Equatable { var frame: CGRect, corner: CGFloat? }
    private(set) var frames: [UUID: Hole] = [:]
    func set(_ id: UUID, _ r: CGRect?, corner: CGFloat? = nil) {
        let h: Hole? = r.map { Hole(frame: $0, corner: corner) }
        if frames[id] != h { frames[id] = h }
    }
}

private struct AboveLines: ViewModifier {
    let corner: CGFloat?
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
            .onDisappear { LineHoles.shared.set(id, nil) }
    }
    private func tell(_ r: CGRect?) { LineHoles.shared.set(id, r, corner: corner) }
}

/// Everywhere but the filled buttons. `top`: under the bar a scrolled tab keeps, which covers them.
struct LineMask: View {
    let top: CGFloat
    var body: some View {
        GeometryReader { geo in
            let o = geo.frame(in: .global).origin
            let holes = LineHoles.shared.frames
            Path { p in
                p.addRect(CGRect(x: -200, y: -200, width: geo.size.width + 400, height: geo.size.height + 400))
                for hole in holes.values where hole.frame.maxY > top && hole.frame.width > 0 {
                    let f = hole.frame
                    let r = CGRect(x: f.minX, y: max(f.minY, top), width: f.width, height: f.maxY - max(f.minY, top))
                    let c = min(hole.corner ?? .infinity, min(r.width, r.height) / 2)
                    p.addRoundedRect(in: r.offsetBy(dx: -o.x, dy: -o.y), cornerSize: CGSize(width: c, height: c))
                }
            }
            .fill(style: FillStyle(eoFill: true))
        }
        .ignoresSafeArea()
    }
}

extension View {
    /// This filled shape hides the contour lines behind it.
    func aboveLines(corner: CGFloat? = nil) -> some View { modifier(AboveLines(corner: corner)) }
}

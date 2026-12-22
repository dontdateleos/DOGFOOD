import SwiftUI

/* SOLID BUTTONS SIT ABOVE THE CONTOUR LINES. The lines are one layer over every page, so a filled
   button tells this register where it is on screen, and the layer leaves that shape out. Only the
   mask reads the register: a scroll redraws nothing else. */
@MainActor @Observable
final class LineHoles {
    static let shared = LineHoles()
    private(set) var frames: [UUID: CGRect] = [:]
    func set(_ id: UUID, _ r: CGRect?) { if frames[id] != r { frames[id] = r } }
}

private struct AboveLines: ViewModifier {
    /// A page kept built but out of sight has no buttons on screen.
    @Environment(\.tabHidden) private var hidden
    @State private var id = UUID()
    @State private var frame: CGRect = .zero
    func body(content: Content) -> some View {
        content
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { r in
                frame = r
                if !hidden { LineHoles.shared.set(id, r) }
            }
            .onChange(of: hidden) { LineHoles.shared.set(id, hidden ? nil : frame) }
            .onDisappear { LineHoles.shared.set(id, nil) }
    }
}

/// Everywhere but the filled buttons. `top`: under the bar a scrolled tab keeps, which covers them.
struct LineMask: View {
    let top: CGFloat
    var body: some View {
        GeometryReader { geo in
            let o = geo.frame(in: .global).origin
            Path { p in
                p.addRect(CGRect(x: -200, y: -200, width: geo.size.width + 400, height: geo.size.height + 400))
                for f in LineHoles.shared.frames.values where f.maxY > top && f.width > 0 {
                    let r = CGRect(x: f.minX, y: max(f.minY, top), width: f.width, height: f.maxY - max(f.minY, top))
                    let c = min(r.width, r.height) / 2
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
    func aboveLines() -> some View { modifier(AboveLines()) }
}

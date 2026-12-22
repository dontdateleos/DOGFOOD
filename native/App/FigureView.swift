import SwiftUI
import AppCore

/* THE EXERCISE FIGURES on screen. AppCore draws a figure as the web's SVG (Figures.Tables.svg);
   this paints that tree with SwiftUI's Canvas: the body's outline as a clip, its three tones of
   dots as patterns, the rim of finer dots through a mask (the outline minus itself nudged up and
   back), the worked muscle in red dots, the implement in ink and card. A moving figure is redrawn
   at most every 66 ms, as on the web, and stands at the end of its move with Reduce Motion on. */
extension Figures {
    /// spec/figures.json, bundled with the app, read on first use.
    static let bundled: Tables? = {
        guard let url = Bundle.main.url(forResource: "figures", withExtension: "json"), let d = try? Data(contentsOf: url) else { return nil }
        return try? Tables(json: d)
    }()
}

/// One exercise figure. `small`: drawn as the drill rows draw it (heavier lines, wider dots, no
/// shading); otherwise large and in full, as the log sheet and How-to draw it.
struct FigureView: View {
    let id: String
    var small = false
    var animate = true
    /// Kept for callers; the stagger now comes from the figure's place among the three that move.
    var offset: Double = 0
    /// Seen from the side (the web's drawing) or the front (only figures with `hasFront`).
    var view: Figures.View = .side
    /// Done right, or with the lift's common fault.
    var form: Figures.Form = .right
    /// Set: the figure stands still at this point of its move (0...1), whatever else is set.
    var manualK: Double? = nil
    /// How fast the loop plays (0.5: half speed).
    var speed: Double = 1
    /// Set: the loop is timed from this moment and always moves (it is not one of the three
    /// staggered figures of a list). This is how a caller knows the current k without the figure
    /// telling it and redrawing the whole screen 15 times a second: the caller puts only its
    /// track or cue label in its own TimelineView (every `Figures.frame`) and asks
    /// `Figures.loop(at: date.timeIntervalSince(epoch), speed: speed)` for the same k and whether
    /// the figure is on its way back. To carry on from a place chosen by hand, set
    /// epoch = now - Figures.time(forK: k, returning: r) / speed.
    var epoch: Date? = nil
    let theme: Theme
    @Environment(\.accessibilityReduceMotion) var reduceMotion
    /// Screenshots hold figures still at the end of the move, as the web shots do.
    #if DEBUG
    static let heldForShots = FigureSheet.figuresHeld
    #else
    static let heldForShots = false
    #endif

    @State private var token: Int? = nil

    /// The drawing at k, in this view and form.
    func node(_ t: Figures.Tables, _ k: Double) -> SVGNode? {
        if view == .side && form == .right { return t.svg(id, k, sm: small, lite: small) }
        return t.svg(id, k, sm: small, lite: small, view: view, form: form)
    }

    var body: some View {
        if let t = Figures.bundled {
            let moving = animate && !reduceMotion && !Self.heldForShots
            if let manualK {
                FigureCanvas(node: node(t, min(1, max(0, manualK))), theme: theme)
            } else if let epoch {
                timed(t, epoch, moving)
            } else {
                staggered(t, moving)
            }
        }
    }

    /// A loop timed from the caller's own start.
    @ViewBuilder func timed(_ t: Figures.Tables, _ epoch: Date, _ moving: Bool) -> some View {
        if moving {
            TimelineView(.periodic(from: .now, by: Figures.frame)) { tl in
                FigureCanvas(node: node(t, Figures.loop(at: tl.date.timeIntervalSince(epoch), speed: speed).k), theme: theme)
            }
        } else {
            FigureCanvas(node: node(t, 1), theme: theme)
        }
    }

    /// One of a screen's figures: only the three nearest the middle move, 0.4 s apart (FigureStage).
    func staggered(_ t: Figures.Tables, _ moving: Bool) -> some View {
        let rank = moving ? token.flatMap { FigureRegistry.shared.live[$0] } : nil
        return Group {
            if let rank {
                TimelineView(.periodic(from: .now, by: Figures.frame)) { tl in
                    FigureCanvas(node: node(t, Figures.k(at: tl.date.timeIntervalSinceReferenceDate * speed, offset: Double(rank) * FigureStage.staggerS)), theme: theme)
                }
            } else {
                FigureCanvas(node: node(t, 1), theme: theme)
            }
        }
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { r in
            guard moving else { return }
            if token == nil { token = FigureRegistry.shared.newId() }
            if let token { FigureRegistry.shared.report(token, r) }
        }
        .onDisappear { if let token { FigureRegistry.shared.report(token, nil) } }
    }
}

/// Where the moving figures are on screen, so each knows whether it is one of the three that move.
@MainActor @Observable
final class FigureRegistry {
    static let shared = FigureRegistry()
    private(set) var live: [Int: Int] = [:]
    @ObservationIgnored private var frames: [Int: (top: Double, bottom: Double)] = [:]
    @ObservationIgnored private var next = 0

    func newId() -> Int { next += 1; return next }

    func report(_ id: Int, _ r: CGRect?) {
        frames[id] = r.map { (top: Double($0.minY), bottom: Double($0.maxY)) }
        let l = FigureStage.live(frames, screenHeight: TapTracker.screenHeight)
        if l != live { live = l }
    }
}

/// A figure's drawing at one moment.
struct FigureCanvas: View {
    let node: SVGNode?
    let theme: Theme
    var body: some View {
        Canvas { ctx, size in
            guard let node else { return }
            SVGPainter(ink: theme.ink, paper: theme.paper, root: node).paint(in: &ctx, size: size)
        }
    }
}

/// Paints the small part of SVG the figures use: svg, defs, g, path (M L H V Q C Z), circle,
/// ellipse, rect; fill, stroke and their opacities, widths, caps, joins and dashes; group
/// opacity; translate and rotate; clip paths, luminance masks and dot patterns.
struct SVGPainter {
    let ink: Color, paper: Color
    private var defs: [String: SVGNode] = [:]
    let root: SVGNode

    init(ink: Color, paper: Color, root: SVGNode) {
        self.ink = ink; self.paper = paper; self.root = root
        var d: [String: SVGNode] = [:]
        Self.collect(root, &d)
        defs = d
    }
    static func collect(_ n: SVGNode, _ d: inout [String: SVGNode]) {
        if let id = n.attr("id"), ["clipPath", "mask", "pattern"].contains(n.name) { d[id] = n }
        for c in n.children ?? [] { collect(c, &d) }
    }

    struct Style {
        var fill: String? = "#000"
        var stroke: String? = nil
        var strokeWidth: CGFloat = 1
        var fillOpacity: Double = 1, strokeOpacity: Double = 1
        var cap: CGLineCap = .butt, join: CGLineJoin = .miter
        var dash: [CGFloat] = []
        func merged(_ n: SVGNode) -> Style {
            var s = self
            for (k, v) in n.attrs {
                switch k {
                case "fill": s.fill = v == "none" ? nil : v
                case "stroke": s.stroke = v == "none" ? nil : v
                case "stroke-width": s.strokeWidth = CGFloat(Double(v) ?? 1)
                case "fill-opacity": s.fillOpacity = Double(v) ?? 1
                case "stroke-opacity": s.strokeOpacity = Double(v) ?? 1
                case "stroke-linecap": s.cap = v == "round" ? .round : v == "square" ? .square : .butt
                case "stroke-linejoin": s.join = v == "round" ? .round : v == "bevel" ? .bevel : .miter
                case "stroke-dasharray": s.dash = v.split(whereSeparator: { $0 == " " || $0 == "," }).compactMap { Double($0) }.map { CGFloat($0) }
                default: break
                }
            }
            return s
        }
        var strokeStyle: StrokeStyle { StrokeStyle(lineWidth: strokeWidth, lineCap: cap, lineJoin: join, miterLimit: 4, dash: dash) }
    }

    func paint(in ctx: inout GraphicsContext, size: CGSize) {
        let vb = (root.attr("viewBox") ?? "0 0 100 100").split(separator: " ").compactMap { Double($0) }.map { CGFloat($0) }
        guard vb.count == 4, vb[2] > 0, vb[3] > 0 else { return }
        let s: CGFloat = min(size.width / vb[2], size.height / vb[3])
        var c = ctx
        // The figure's box clips what spills past it (the floor line), as an inline <svg> does.
        c.clip(to: Path(CGRect(origin: .zero, size: size)))
        c.translateBy(x: (size.width - vb[2] * s) / 2 - vb[0] * s, y: (size.height - vb[3] * s) / 2 - vb[1] * s)
        c.scaleBy(x: s, y: s)
        let all = CGRect(x: vb[0], y: vb[1], width: vb[2], height: vb[3])
        for ch in root.children ?? [] {
            // The floor runs the whole width of the view, so it sits centred under the figure
            // (as drawn it is -60 to 340, wherever the figure stands).
            if ch.attr("d") == "M-60 272H340" {
                let left = vb[0] - (size.width - vb[2] * s) / 2 / s
                var line = Path()
                line.move(to: CGPoint(x: left, y: 272)); line.addLine(to: CGPoint(x: left + size.width / s, y: 272))
                c.stroke(line, with: .color(ink.opacity(0.45)), lineWidth: CGFloat(Double(ch.attr("stroke-width") ?? "") ?? 0.8))
                continue
            }
            draw(ch, &c, Style(), all)
        }
    }

    // MARK: colours

    func color(_ v: String) -> Color? {
        switch v {
        case "currentColor": return ink
        case let x where x.hasPrefix("var(--pm-bg"): return paper
        default: return Self.hex(v)
        }
    }
    static func hex(_ v: String) -> Color? {
        guard v.hasPrefix("#") else { return nil }
        var h = String(v.dropFirst())
        if h.count == 3 { h = h.map { "\($0)\($0)" }.joined() }
        guard h.count == 6, let n = UInt32(h, radix: 16) else { return nil }
        return Color(red: Double((n >> 16) & 0xFF) / 255, green: Double((n >> 8) & 0xFF) / 255, blue: Double(n & 0xFF) / 255)
    }
    /// How white a mask's paint is (luminance masks: white shows, black hides).
    static func isLight(_ v: String?) -> Bool { v == "#fff" || v == "#ffffff" || v == "white" }
    static func ref(_ v: String?) -> String? {
        guard let v, v.hasPrefix("url(#"), v.hasSuffix(")") else { return nil }
        return String(v.dropFirst(5).dropLast())
    }

    // MARK: shapes

    static func num(_ n: SVGNode, _ k: String) -> CGFloat { CGFloat(Double(n.attr(k) ?? "") ?? 0) }
    static func shape(_ n: SVGNode) -> Path? {
        switch n.name {
        case "path": return n.attr("d").map(pathData)
        case "circle":
            let r = num(n, "r"); return Path(ellipseIn: CGRect(x: num(n, "cx") - r, y: num(n, "cy") - r, width: 2 * r, height: 2 * r))
        case "ellipse":
            let rx = num(n, "rx"), ry = num(n, "ry"); return Path(ellipseIn: CGRect(x: num(n, "cx") - rx, y: num(n, "cy") - ry, width: 2 * rx, height: 2 * ry))
        case "rect":
            let r = CGRect(x: num(n, "x"), y: num(n, "y"), width: num(n, "width"), height: num(n, "height")), rx = num(n, "rx")
            return rx > 0 ? Path(roundedRect: r, cornerRadius: rx) : Path(r)
        default: return nil
        }
    }
    /// Path data, absolute commands only (all the figures write).
    static func pathData(_ d: String) -> Path {
        var p = Path(), nums: [CGFloat] = [], cmd: Character = "M", cur = CGPoint.zero
        func flush() {
            var i = 0
            func take(_ n: Int) -> [CGFloat]? { guard i + n <= nums.count else { return nil }; defer { i += n }; return Array(nums[i..<i + n]) }
            switch cmd {
            case "M":
                var first = true
                while let a = take(2) { cur = CGPoint(x: a[0], y: a[1]); if first { p.move(to: cur); first = false } else { p.addLine(to: cur) } }
            case "L": while let a = take(2) { cur = CGPoint(x: a[0], y: a[1]); p.addLine(to: cur) }
            case "H": while let a = take(1) { cur = CGPoint(x: a[0], y: cur.y); p.addLine(to: cur) }
            case "V": while let a = take(1) { cur = CGPoint(x: cur.x, y: a[0]); p.addLine(to: cur) }
            case "Q": while let a = take(4) { cur = CGPoint(x: a[2], y: a[3]); p.addQuadCurve(to: cur, control: CGPoint(x: a[0], y: a[1])) }
            case "C": while let a = take(6) { cur = CGPoint(x: a[4], y: a[5]); p.addCurve(to: cur, control1: CGPoint(x: a[0], y: a[1]), control2: CGPoint(x: a[2], y: a[3])) }
            case "Z", "z": p.closeSubpath()
            default: break
            }
            nums.removeAll(keepingCapacity: true)
        }
        var numText = ""
        func endNum() { if !numText.isEmpty, let v = Double(numText) { nums.append(CGFloat(v)) }; numText = "" }
        for ch in d {
            if ch.isLetter && ch != "e" && ch != "E" { endNum(); flush(); cmd = ch; if ch == "Z" || ch == "z" { flush() } }
            else if ch == "-" && !numText.isEmpty && numText.last != "e" && numText.last != "E" { endNum(); numText = "-" }
            else if ch == " " || ch == "," { endNum() }
            else { numText.append(ch) }
        }
        endNum(); flush()
        return p
    }
    static func transformed(_ n: SVGNode, _ c: inout GraphicsContext) {
        guard let t = n.attr("transform") else { return }
        var rest = Substring(t)
        while let open = rest.firstIndex(of: "("), let close = rest.firstIndex(of: ")") {
            let name = rest[..<open].trimmingCharacters(in: .whitespaces)
            let args = rest[rest.index(after: open)..<close].split(whereSeparator: { $0 == " " || $0 == "," }).compactMap { Double($0) }
            if name == "translate", !args.isEmpty { c.translateBy(x: args[0], y: args.count > 1 ? args[1] : 0) }
            if name == "rotate", !args.isEmpty { c.rotate(by: .degrees(args[0])) }
            rest = rest[rest.index(after: close)...]
        }
    }

    // MARK: drawing

    func draw(_ n: SVGNode, _ ctx: inout GraphicsContext, _ style: Style, _ bounds: CGRect) {
        switch n.name {
        case "defs", "clipPath", "mask", "pattern": return
        case "g":
            let st = style.merged(n)
            var c = ctx
            var b = bounds
            Self.transformed(n, &c)
            if let id = Self.ref(n.attr("clip-path")), let cp = defs[id] {
                let shapes = (cp.children ?? []).compactMap(Self.shape)
                c.clipToLayer { l in for s in shapes { l.fill(s, with: .color(.black)) } }
                b = b.intersection(shapes.reduce(CGRect.null) { $0.union($1.boundingRect) })
            }
            if let id = Self.ref(n.attr("mask")), let m = defs[id] {
                // A luminance mask as alpha clips: each run of white paint clips to what it covers,
                // each run of black after it clips to what it does not (black before any white
                // hides nothing more). The figures' masks are white, then black.
                var runs: [(light: Bool, items: [(SVGNode, Style, [SVGNode])])] = []
                Self.flatten(m.children ?? [], Style(), [], &runs)
                var lit = CGRect.null, seenLight = false
                for run in runs {
                    if !run.light && !seenLight { continue }
                    if run.light { seenLight = true }
                    c.clipToLayer(options: run.light ? [] : .inverse) { l in
                        for (shape, st, groups) in run.items { self.fillMask(shape, st, groups, &l, &lit, run.light) }
                    }
                }
                b = b.intersection(lit)
            }
            if b.isNull || b.isEmpty { return }
            let op = Double(n.attr("opacity") ?? "1") ?? 1
            if op < 1 {
                c.opacity = op
                c.drawLayer { l in for ch in n.children ?? [] { self.draw(ch, &l, st, b) } }
            } else {
                for ch in n.children ?? [] { draw(ch, &c, st, b) }
            }
        default:
            guard let path = Self.shape(n) else { return }
            let st = style.merged(n)
            if let fill = st.fill {
                if let pid = Self.ref(fill), let pat = defs[pid] { fillPattern(path, pat, &ctx, bounds, st.fillOpacity) }
                else if let col = color(fill) { ctx.fill(path, with: .color(col.opacity(st.fillOpacity))) }
            }
            if let stroke = st.stroke, let col = color(stroke) {
                ctx.stroke(path, with: .color(col.opacity(st.strokeOpacity)), style: st.strokeStyle)
            }
        }
    }

    /// A mask's shapes in order, each with its style and the groups above it (for their
    /// transforms), in runs of the same paint.
    static func flatten(_ nodes: [SVGNode], _ style: Style, _ groups: [SVGNode], _ runs: inout [(light: Bool, items: [(SVGNode, Style, [SVGNode])])]) {
        for n in nodes {
            let st = style.merged(n)
            if n.name == "g" { flatten(n.children ?? [], st, groups + [n], &runs); continue }
            guard shape(n) != nil else { continue }
            let light = isLight(st.fill ?? st.stroke)
            if runs.last?.light == light { runs[runs.count - 1].items.append((n, st, groups)) } else { runs.append((light, [(n, st, groups)])) }
        }
    }
    func fillMask(_ n: SVGNode, _ st: Style, _ groups: [SVGNode], _ l: inout GraphicsContext, _ lit: inout CGRect, _ light: Bool) {
        guard let path = Self.shape(n) else { return }
        var c = l
        for g in groups { Self.transformed(g, &c) }
        if st.fill != nil { c.fill(path, with: .color(.white)) }
        if st.stroke != nil { c.stroke(path, with: .color(.white), style: st.strokeStyle) }
        if light && groups.allSatisfy({ $0.attr("transform") == nil }) {
            lit = lit.union(path.boundingRect.insetBy(dx: -st.strokeWidth, dy: -st.strokeWidth))
        }
    }

    /// A shape filled with a dot pattern (patternUnits userSpaceOnUse: dots on a fixed grid).
    func fillPattern(_ path: Path, _ pat: SVGNode, _ ctx: inout GraphicsContext, _ bounds: CGRect, _ opacity: Double) {
        guard let dotNode = pat.children?.first else { return }
        let w = Self.num(pat, "width"), cx = Self.num(dotNode, "cx"), cy = Self.num(dotNode, "cy"), r = Self.num(dotNode, "r")
        guard w > 0, r > 0, let col = color(dotNode.attr("fill") ?? "#000") else { return }
        let area = path.boundingRect.intersection(bounds)
        if area.isNull || area.isEmpty { return }
        var c = ctx
        c.clip(to: path)
        var dots = Path()
        let i0 = Int(((area.minX - cx - r) / w).rounded(.down)), i1 = Int(((area.maxX - cx + r) / w).rounded(.up))
        let j0 = Int(((area.minY - cy - r) / w).rounded(.down)), j1 = Int(((area.maxY - cy + r) / w).rounded(.up))
        for j in j0...max(j0, j1) {
            for i in i0...max(i0, i1) { dots.addEllipse(in: CGRect(x: cx + CGFloat(i) * w - r, y: cy + CGFloat(j) * w - r, width: 2 * r, height: 2 * r)) }
        }
        c.fill(dots, with: .color(col.opacity(opacity)))
    }
}

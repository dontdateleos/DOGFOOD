import SwiftUI
import AppCore

/* THE FIGURES' PICTURES. A body takes a moment to light, so its move is cut into steps, each drawn once off
   the main thread and kept: at rest a figure needs one, moving it needs them all. While they arrive it shows
   the nearest one it has, so it is never blank after the first. */

/// The two bodies (Resources/Body, made by tools/body/app-mesh.py), read on first use.
enum BodyModels {
    static let man = load("body-male"), woman = load("body-female")
    private static func load(_ n: String) -> BodyMesh? {
        data(n).flatMap { BodyMesh($0) }
    }
    static func data(_ n: String) -> Data? { Bundle.main.url(forResource: n, withExtension: "bin").flatMap { try? Data(contentsOf: $0) } }
}

/// One step of a figure's move, drawn.
final class BodyFrame: @unchecked Sendable {
    let image: CGImage, back: SVGNode, front: SVGNode
    init(image: CGImage, back: SVGNode, front: SVGNode) { self.image = image; self.back = back; self.front = front }
}

/// Which figure, from where, on whom and how large.
struct BodyShot: Hashable, Sendable {
    let id: String, view: Figures.View, form: Figures.Form, woman: Bool, black: Bool
    var px: Int
    let small: Bool

    static let steps = 20
    static func step(_ k: Double) -> Int { Int((min(1, max(0, k)) * Double(steps)).rounded()) }
    static func k(_ step: Int) -> Double { Double(step) / Double(steps) }

    func draw(_ step: Int) -> BodyFrame? {
        guard let mesh = woman ? BodyModels.woman : BodyModels.man,
              let b = Figures.bundled?.body(id, Self.k(step), view: view, form: form) else { return nil }
        let im = b.image(mesh, px: px, black: black, small: small)
        guard let p = CGDataProvider(data: Data(im.rgba) as CFData), let space = CGColorSpace(name: CGColorSpace.sRGB),
              let cg = CGImage(width: im.side, height: im.side, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: im.side * 4, space: space,
                               bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue), provider: p, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
        else { return nil }
        return BodyFrame(image: cg, back: b.back, front: b.front)
    }
}

/// Draws two at a time, the first step a screen needs before anyone's loop, and keeps what it drew.
final class BodyStudio: @unchecked Sendable {
    static let shared = BodyStudio()
    private let kept = NSCache<NSString, BodyFrame>()
    private let queue = OperationQueue()
    private init() {
        kept.totalCostLimit = 96 << 20
        queue.maxConcurrentOperationCount = 2
        queue.qualityOfService = .userInitiated
    }
    private func key(_ s: BodyShot, _ step: Int) -> NSString {
        "\(s.id)|\(s.view.rawValue)|\(s.form.rawValue)|\(s.woman)|\(s.black)|\(s.px)|\(s.small)|\(step)" as NSString
    }
    /// The poses and both bodies, read before the first page that needs them.
    func warm() {
        queue.addOperation { _ = Figures.bundled; _ = BodyModels.man; _ = BodyModels.woman }
    }
    func have(_ s: BodyShot, _ step: Int) -> BodyFrame? { kept.object(forKey: key(s, step)) }

    func frame(_ s: BodyShot, _ step: Int, first: Bool) async -> BodyFrame? {
        if let f = have(s, step) { return f }
        let stop = Flag()
        return await withTaskCancellationHandler {
            await withCheckedContinuation { c in
                let op = BlockOperation { [self] in
                    if stop.on { c.resume(returning: nil); return }
                    if let f = have(s, step) { c.resume(returning: f); return }
                    let f = s.draw(step)
                    if let f { kept.setObject(f, forKey: key(s, step), cost: s.px * s.px * 4) }
                    c.resume(returning: f)
                }
                op.queuePriority = first ? .high : .normal
                queue.addOperation(op)
            }
        } onCancel: { stop.set() }
    }

    private final class Flag: @unchecked Sendable {
        private let lock = NSLock(); private var v = false
        var on: Bool { lock.lock(); defer { lock.unlock() }; return v }
        func set() { lock.lock(); v = true; lock.unlock() }
    }
}

/// The steps one figure on screen has so far.
@MainActor @Observable
final class BodyReel {
    private var frames: [Int: BodyFrame] = [:]
    /// Watched: a still figure reads only this until its sharp picture is in.
    private var shot: BodyShot? = nil
    /// A small one of the same figure, drawn in a fraction of the time, up until the sharp one is ready.
    private var quick: (id: String, frame: BodyFrame)? = nil
    /// A figure on a loop stands in the pose it was last seen in until every step is drawn and the loop comes round to it.
    @ObservationIgnored private var held: Int? = nil
    @ObservationIgnored private var going = false

    func nearest(_ id: String, _ step: Int, loops: Bool) -> BodyFrame? {
        // Another figure's picture is never shown under this one's name.
        let at = stand(step, loops: loops)
        guard let shot, shot.id == id else { return quick?.id == id ? quick?.frame : nil }
        if let f = frames[at] { return f }
        return frames.min { abs($0.key - at) < abs($1.key - at) }?.value
    }
    /// The step to show for the one asked for.
    func stand(_ step: Int, loops: Bool) -> Int {
        guard loops else { held = step; going = false; return step }
        let at = held ?? step
        held = at
        if !going, frames.count > BodyShot.steps, at == step { going = true }
        if going { held = step; return step }
        return at
    }

    /// The step needed now, then, for a moving figure, the rest: far apart first, then those between.
    func load(_ s: BodyShot, at step: Int, whole: Bool) async {
        if shot?.id != s.id, quick?.id != s.id, s.px > 200 {
            var small = s; small.px = 128
            if let f = await BodyStudio.shared.frame(small, step, first: true) { quick = (s.id, f) }
            guard !Task.isCancelled else { return }
        }
        if shot != s, let f = await BodyStudio.shared.frame(s, step, first: true), !Task.isCancelled { frames = [step: f]; going = false; shot = s }
        guard !Task.isCancelled, shot == s else { return }
        if frames[step] == nil, let f = await BodyStudio.shared.frame(s, step, first: true), !Task.isCancelled { frames[step] = f }
        guard whole else { return }
        var order: [Int] = []
        for gap in [BodyShot.steps, 5, 2, 1] { for i in stride(from: 0, through: BodyShot.steps, by: gap) where !order.contains(i) { order.append(i) } }
        for i in order where frames[i] == nil {
            guard !Task.isCancelled else { return }
            if let f = await BodyStudio.shared.frame(s, i, first: false), !Task.isCancelled, shot == s { frames[i] = f }
        }
    }
}

/// A figure at k, from the steps drawn so far.
struct BodyPicture: View {
    let id: String, view: Figures.View, form: Figures.Form, woman: Bool, black: Bool, small: Bool
    let k: Double
    /// It moves, or is moved by hand: every step is wanted.
    let whole: Bool
    /// It moves by itself, rather than under a finger.
    var loops = false
    let theme: Theme
    @Environment(\.displayScale) private var scale
    @State private var reel = BodyReel()

    var body: some View {
        GeometryReader { g in
            let shot = BodyShot(id: id, view: view, form: form, woman: woman, black: black, px: pixels(min(g.size.width, g.size.height)), small: small)
            let step = BodyShot.step(k)
            BodyStill(frame: reel.nearest(id, step, loops: loops), theme: theme)
                .task(id: Want(shot: shot, step: whole ? nil : step)) {
                    guard shot.px > 0 else { return }
                    await reel.load(shot, at: reel.stand(step, loops: loops), whole: whole)
                }
        }
    }
    private struct Want: Hashable { let shot: BodyShot, step: Int? }

    /// Sharp enough for its size, in steps of 32 so a layout that settles does not draw it twice.
    private func pixels(_ side: CGFloat) -> Int {
        guard side > 8 else { return 0 }
        let want = Int((side * scale / 32).rounded(.up)) * 32
        return small ? min(256, max(128, want)) : min(640, max(256, want))
    }
}

/// One drawn step: the lines behind, the body, the lines in front, fitted and centred alike.
struct BodyStill: View {
    let frame: BodyFrame?
    let theme: Theme
    var body: some View {
        ZStack {
            if let frame {
                FigureCanvas(node: frame.back, theme: theme)
                Image(decorative: frame.image, scale: 1).resizable().interpolation(.high).aspectRatio(1, contentMode: .fit)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                FigureCanvas(node: frame.front, theme: theme)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

import SwiftUI
import AppCore

/* THE BODY THAT TURNS (Progress, Muscles). AppCore's BodyStand draws it, a muscle as bright as it is told. A
   picture takes a moment, so it is made off the main thread and kept: one sharp one where the body rests, and a
   lighter one every six degrees round it, which a finger runs through. What is not drawn yet shows the nearest. */

/// What the body shows and how close.
struct BodyLook: Equatable, Sendable {
    let woman: Bool, black: Bool
    var frame: BodyStand.Frame = .whole
    let levels: [String: Double]
    /// One muscle shown pale where it has no light.
    var mark: String? = nil

    var key: String {
        let l = levels.keys.sorted().map { "\($0)=\(Int((levels[$0] ?? 0) * 100))" }.joined(separator: ",")
        return "\(woman)|\(black)|\(frame.middle)|\(frame.width)|\(frame.height)|\(mark ?? "")|\(l)"
    }
}

/// One side of it, drawn. `view` is kept for the sharp one only: it knows what is under a finger.
final class StandFrame: @unchecked Sendable {
    let image: CGImage, view: BodyView?
    init(image: CGImage, view: BodyView?) { self.image = image; self.view = view }
}

/// Draws two at a time, what the finger needs before the rest, and keeps what it drew.
final class StandStudio: @unchecked Sendable {
    static let shared = StandStudio()
    private static let man = BodyModels.man.map { BodyStand($0, form: BodyModels.data("body-form-male")) }, woman = BodyModels.woman.map { BodyStand($0, form: BodyModels.data("body-form-female")) }
    static let degrees = 6, steps = 60
    private let kept = NSCache<NSString, StandFrame>()
    private let queue = OperationQueue()
    private init() {
        kept.totalCostLimit = 48 << 20
        queue.maxConcurrentOperationCount = 2
        queue.qualityOfService = .userInitiated
    }

    /// Which of the steps round the body an angle is nearest.
    static func step(_ angle: Double) -> Int {
        let s = Int((angle / Double(degrees)).rounded()) % steps
        return s < 0 ? s + steps : s
    }

    func frame(_ look: BodyLook, px: Int, step: Int, quick: Bool, first: Bool) async -> StandFrame? {
        let key = "\(look.key)|\(px)|\(quick)|\(step)" as NSString
        if let f = kept.object(forKey: key) { return f }
        let stop = StopFlag()
        return await withTaskCancellationHandler {
            await withCheckedContinuation { c in
                let op = BlockOperation { [self] in
                    if stop.on { c.resume(returning: nil); return }
                    if let f = kept.object(forKey: key) { c.resume(returning: f); return }
                    let f = Self.draw(look, px: px, step: step, quick: quick)
                    if let f { kept.setObject(f, forKey: key, cost: f.image.bytesPerRow * f.image.height) }
                    c.resume(returning: f)
                }
                op.queuePriority = first ? .high : .low
                queue.addOperation(op)
            }
        } onCancel: { stop.set() }
    }

    private static func draw(_ look: BodyLook, px: Int, step: Int, quick: Bool) -> StandFrame? {
        guard let body = look.woman ? woman : man else { return nil }
        let v = body.view(Double(step * Self.degrees), frame: look.frame, px: px, levels: look.levels, mark: look.mark, black: look.black, quick: quick)
        guard let p = CGDataProvider(data: Data(v.rgba) as CFData), let space = CGColorSpace(name: CGColorSpace.sRGB),
              let cg = CGImage(width: v.width, height: v.height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: v.width * 4, space: space,
                               bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue), provider: p, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
        else { return nil }
        return StandFrame(image: cg, view: quick ? nil : v)
    }

    private final class StopFlag: @unchecked Sendable {
        private let lock = NSLock(); private var v = false
        var on: Bool { lock.lock(); defer { lock.unlock() }; return v }
        func set() { lock.lock(); v = true; lock.unlock() }
    }
}

/// The sides one body on screen has so far.
@MainActor @Observable
final class StandReel {
    private var frames: [Int: StandFrame] = [:]
    private var sharp: [Int: StandFrame] = [:]
    @ObservationIgnored private var shown: BodyLook? = nil

    func nearest(_ step: Int) -> StandFrame? {
        if let f = sharp[step] ?? frames[step] { return f }
        func far(_ i: Int) -> Int { let d = abs(i - step); return min(d, StandStudio.steps - d) }
        let a = frames.min { far($0.key) < far($1.key) }, b = sharp.min { far($0.key) < far($1.key) }
        guard let a else { return b?.value }
        guard let b else { return a.value }
        return far(b.key) <= far(a.key) ? b.value : a.value
    }
    func under(_ step: Int) -> BodyView? { sharp[step]?.view }

    /// The side needed now: a light picture while it turns, a sharp one at rest; then, for `whole`, the way round.
    func load(_ look: BodyLook, px: Int, step: Int, moving: Bool, whole: Bool) async {
        let studio = StandStudio.shared, small = max(160, px / 2)
        if shown != look {
            guard let f = await studio.frame(look, px: px, step: step, quick: false, first: true), !Task.isCancelled else { return }
            shown = look; frames = [:]; sharp = [step: f]
        } else if moving {
            // Kept even when the finger has gone on: it is still that side of the body.
            if frames[step] == nil, let f = await studio.frame(look, px: small, step: step, quick: true, first: true), shown == look { frames[step] = f }
            return
        } else if sharp[step] == nil, let f = await studio.frame(look, px: px, step: step, quick: false, first: true), shown == look { sharp = [step: f] }
        guard whole else { return }
        // Nearest sides first, both ways.
        for d in 1...(StandStudio.steps / 2) {
            for i in [(step + d) % StandStudio.steps, (step - d + StandStudio.steps) % StandStudio.steps] where frames[i] == nil {
                guard !Task.isCancelled else { return }
                if let f = await studio.frame(look, px: small, step: i, quick: true, first: false), !Task.isCancelled, shown == look { frames[i] = f }
            }
        }
    }
}

/// The side nearest an angle; it runs through those between when the angle is animated.
private struct StandPicture: View, Animatable {
    var angle: Double
    let reel: StandReel
    var animatableData: Double {
        get { angle }
        set { angle = newValue }
    }
    var body: some View {
        if let f = reel.nearest(StandStudio.step(angle)) {
            Image(decorative: f.image, scale: 1).resizable().interpolation(.high)
        } else { Color.clear }
    }
}

/// The body, turned by a finger going sideways, a muscle opened by a tap.
struct BodyTurner: View {
    @Environment(AppModel.self) private var app
    @Environment(\.displayScale) private var scale
    @Environment(\.accessibilityReduceMotion) private var reduce
    @Environment(\.tabPeek) private var peek
    let look: BodyLook
    @Binding var angle: Double
    /// Every muscle as VoiceOver finds it (none: the picture is only a picture).
    var places: [MusclesScreen.Place] = []
    let tap: (String) -> Void
    @State private var reel = StandReel()
    @State private var from: Double? = nil
    /// This stroke is a scroll, not a turn.
    @State private var scrolls = false
    @State private var area: CGRect = .zero
    @GestureState private var held = false

    private struct Want: Equatable { let look: BodyLook, px: Int, step: Int, moving: Bool, whole: Bool }

    var body: some View {
        GeometryReader { g in
            let want = Want(look: look, px: pixels(g.size.width), step: StandStudio.step(angle), moving: from != nil, whole: !peek && look.frame == .whole)
            StandPicture(angle: angle, reel: reel)
                .frame(width: g.size.width, height: g.size.height)
                .accessibilityHidden(true)
                .contentShape(Rectangle())
                .simultaneousGesture(turn)
                .simultaneousGesture(SpatialTapGesture().onEnded { t in touched(t.location, g.size) })
                .overlay { spots(g.size) }
                .task(id: want) {
                    guard want.px > 0 else { return }
                    await reel.load(want.look, px: want.px, step: want.step, moving: want.moving, whole: want.whole)
                }
        }
        // The tab swipe keeps off it.
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { r in area = r; if !peek { app.ownSwipe = r } }
        .onChange(of: peek) { app.ownSwipe = peek ? nil : area }
        .onDisappear { if app.ownSwipe == area { app.ownSwipe = nil } }
        // A stroke the page's scroll took over ends here.
        .onChange(of: held) { if !held { from = nil; scrolls = false } }
    }

    /// Sharp enough for its size, in steps of 32, and never so large that it is slow.
    private func pixels(_ width: CGFloat) -> Int {
        guard width > 8 else { return 0 }
        return min(576, max(256, Int((width * scale / 32).rounded(.up)) * 32))
    }

    /// Half a turn for about a screen's width; let go quickly, it carries on a little.
    private var turn: some Gesture {
        DragGesture(minimumDistance: 8, coordinateSpace: .global)
            .updating($held) { _, s, _ in s = true }
            .onChanged { d in
                if scrolls { return }
                if from == nil {
                    guard abs(d.translation.width) > abs(d.translation.height) else { scrolls = true; return }
                    if !peek { app.ownSwipe = area }
                    from = angle
                }
                if let from { angle = from - Double(d.translation.width) * 0.55 }
            }
            .onEnded { d in
                guard let start = from else { return }
                let on = start - Double(d.predictedEndTranslation.width) * 0.55, most = angle + max(-60, min(60, on - angle))
                from = nil
                // Only where the sides between are drawn already.
                if !reduce, look.frame == .whole { withAnimation(.easeOut(duration: 0.45)) { angle = most } }
            }
    }

    private func touched(_ p: CGPoint, _ size: CGSize) {
        guard size.width > 0, size.height > 0, let v = reel.under(StandStudio.step(angle)) else { return }
        // Within a fingertip of a muscle is that muscle.
        if let a = v.area(x: p.x / size.width, y: p.y / size.height, reach: 16 / size.width) { Haptics.play(.tap); tap(a) }
    }

    /// Each muscle as its own element, as high on the body as it is.
    private func spots(_ size: CGSize) -> some View {
        ZStack {
            ForEach(places, id: \.area) { p in
                Color.clear.frame(width: 88, height: 44)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(p.spoken)
                    .accessibilityHint("Opens this muscle")
                    .accessibilityAddTraits(.isButton)
                    .accessibilityAction { tap(p.area) }
                    .position(x: size.width / 2, y: size.height * look.frame.down(p.area))
            }
        }
        .allowsHitTesting(false)
    }
}

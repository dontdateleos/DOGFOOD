import SwiftUI
import AVFoundation
import QuartzCore
import AppCore

/* TRAIN'S FIGURE, MOVING (owner, 1 January 2027): as the app opens the camera comes down from over the shoulder into
   the profile, then stays and the figure breathes, the page's lines swelling a little with it. Two short films a figure and a
   theme (Resources/Body/figure-*.mp4, made by tools/body/film): `in` once a launch, `on` round and round. Each
   frame is the figure's colours over its cover, one above the other; they are put together here so the page and its
   lines show round it. Read a frame at a time with AVAssetReader, not a player: nothing touches the sound (music keeps
   playing) or keeps the screen awake. The still picture stands in with Reduce Motion, in Low Power Mode, in the
   screenshots and if a film can't be read; the films end and start on that same pose. */

/// One film, read in order off the main thread.
actor FigureFilm {
    /// Where the films sit on the drawing (TrainFigure.drawn), and how they are made.
    static let box = CGRect(x: -34, y: 4, width: 480, height: 496)
    static let arrival = 4.875, breath = 6.0

    struct Frame: @unchecked Sendable { let image: CGImage, time: Double }

    private let url: URL, from: Double
    private var reader: AVAssetReader? = nil
    private var output: AVAssetReaderTrackOutput? = nil
    private var ready: Frame? = nil
    private var opened = false

    init?(_ name: String, from: Double = 0) {
        guard let u = Bundle.main.url(forResource: name, withExtension: "mp4") else { return nil }
        url = u; self.from = from
    }

    /// The first frame, ahead of its time, so one film follows another without a hitch.
    func prime() async { if ready == nil, !opened { ready = await read() } }

    func next() async -> Frame? {
        if let r = ready { ready = nil; return r }
        return await read()
    }

    func close() { reader?.cancelReading(); reader = nil; output = nil; ready = nil }

    private func open() async {
        opened = true
        let asset = AVURLAsset(url: url)
        guard let track = try? await asset.loadTracks(withMediaType: .video).first, let r = try? AVAssetReader(asset: asset) else { return }
        let o = AVAssetReaderTrackOutput(track: track, outputSettings: [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA])
        o.alwaysCopiesSampleData = false
        guard r.canAdd(o) else { return }
        r.add(o)
        if from > 0 { r.timeRange = CMTimeRange(start: CMTime(seconds: from, preferredTimescale: 600), duration: .positiveInfinity) }
        guard r.startReading() else { return }
        reader = r; output = o
    }

    private func read() async -> Frame? {
        if !opened { await open() }
        guard let b = output?.copyNextSampleBuffer() else { return nil }
        guard let p = CMSampleBufferGetImageBuffer(b), let i = Self.join(p) else { return nil }
        return Frame(image: i, time: CMSampleBufferGetPresentationTimeStamp(b).seconds)
    }

    /// The top half's colours with the bottom half as how solid they are.
    private static func join(_ p: CVPixelBuffer) -> CGImage? {
        CVPixelBufferLockBaseAddress(p, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(p, .readOnly) }
        guard let base = CVPixelBufferGetBaseAddress(p) else { return nil }
        let w = CVPixelBufferGetWidth(p), h = CVPixelBufferGetHeight(p) / 2, row = CVPixelBufferGetBytesPerRow(p)
        var out = Data(count: w * h * 4)
        out.withUnsafeMutableBytes { (raw: UnsafeMutableRawBufferPointer) in
            guard let to = raw.bindMemory(to: UInt32.self).baseAddress else { return }
            for y in 0..<h {
                let c = base.advanced(by: y * row).assumingMemoryBound(to: UInt32.self)
                let m = base.advanced(by: (y + h) * row).assumingMemoryBound(to: UInt32.self)
                let t = to.advanced(by: y * w)
                for x in 0..<w {
                    let a = (m[x] >> 8) & 255
                    if a < 2 { t[x] = 0; continue }
                    // The colours are already times the cover; the film's own rounding never takes them past it.
                    let v = c[x], b = min(v & 255, a), g = min((v >> 8) & 255, a), r = min((v >> 16) & 255, a)
                    t[x] = a << 24 | r << 16 | g << 8 | b
                }
            }
        }
        guard let d = CGDataProvider(data: out as CFData), let space = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
        return CGImage(width: w, height: h, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: w * 4, space: space,
                       bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue),
                       provider: d, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
    }
}

/// Where a dot is as the figure breathes, the same breath the films were drawn with. It shows once the camera is still.
struct FigureDot: Equatable {
    /// On the still picture.
    let at: CGPoint
    /// How far a breath lifts it, and how far it widens there.
    let lift: CGFloat, widen: CGFloat

    /// `long`: how long the breath it is in lasts.
    func place(_ t: Double, long: Double) -> CGPoint {
        let breath = pow(0.5 - 0.5 * cos(2 * .pi * t / long), 1.25)
        return CGPoint(x: 276 + (at.x - 276) * (1 + breath * widen), y: at.y - breath * lift)
    }
}

/// The picture that moves, and the dots that go with it. Drawn straight into layers, so a frame costs no SwiftUI.
final class FigureLayerView: UIView {
    private let picture = CALayer()
    private var dots: [CALayer] = []
    private var spots: [FigureDot] = []
    private var scale: CGFloat = 1
    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false; isAccessibilityElement = false
        picture.contentsGravity = .resize
        layer.addSublayer(picture)
    }
    required init?(coder: NSCoder) { nil }

    func lay(scale: CGFloat, left: CGFloat, white: Bool, spots: [FigureDot]) {
        let b = FigureFilm.box
        CATransaction.begin(); CATransaction.setDisableActions(true)
        self.scale = scale; self.left = left
        picture.frame = CGRect(x: left + b.minX * scale, y: b.minY * scale, width: b.width * scale, height: b.height * scale)
        if spots != self.spots || white != self.white {
            self.spots = spots; self.white = white
            dots.forEach { $0.removeFromSuperlayer() }
            dots = spots.map { _ in
                let d = CALayer(); d.bounds = CGRect(x: 0, y: 0, width: BodyDot.size, height: BodyDot.size)
                d.contents = BodyDot.picture(white).cgImage
                layer.addSublayer(d); return d
            }
        }
        put(time, dotsIn: shown)
        CATransaction.commit()
    }
    private var white = true
    private var left: CGFloat = 0, time = 0.0, long = FigureFilm.breath, shown: Float = 0

    func show(_ image: CGImage?, at t: Double, long: Double, dotsIn: Float) {
        self.long = long
        CATransaction.begin(); CATransaction.setDisableActions(true)
        picture.contents = image
        put(t, dotsIn: dotsIn)
        CATransaction.commit()
    }
    private func put(_ t: Double, dotsIn: Float) {
        time = t; shown = dotsIn
        for (d, s) in zip(dots, spots) {
            let p = s.place(t, long: long)
            d.position = CGPoint(x: left + p.x * scale, y: p.y * scale); d.opacity = dotsIn
        }
    }
}

/// Plays the films into that view: the arrival if it is to, then the breathing until told to stop.
@MainActor
final class FigurePlayer {
    let view = FigureLayerView()
    var paused = false
    /// The arrival is still wanted: not once the still picture has shown.
    var arrive = true
    private var run: Task<Void, Never>? = nil
    /// A breath starts.
    var breathed: () -> Void = {}
    private var name = ""
    /// Where the breath had got to, so a stop and a start carry on from there.
    private var at = 0.0

    /// `live`: the first frame is up (true), or there is no film to show (false).
    func start(_ name: String, arriving: Bool, live: @escaping (Bool) -> Void) {
        guard run == nil || name != self.name else { return }
        stop(); self.name = name
        run = Task { [weak self] in
            var told = false, misses = 0
            func tell(_ v: Bool) { if !told || !v { told = true; live(v) } }
            if arriving, let film = FigureFilm("figure-\(name)-in") {
                await self?.play(film, arriving: true) { tell(true) }
            }
            var film = FigureFilm("figure-\(name)-on", from: arriving ? 0 : self?.at ?? 0)
            while !Task.isCancelled, let f = film {
                let following = FigureFilm("figure-\(name)-on")
                await following?.prime()
                let through = await self?.play(f, arriving: false) { tell(true) } ?? false
                if Task.isCancelled { return }
                // Cut short (the phone was locked, and took the reader with it): carried on from the same place.
                if through { misses = 0; self?.at = 0; film = following } else {
                    if UIApplication.shared.applicationState == .active { misses += 1 }
                    if misses > 3 { break }
                    await following?.close()
                    try? await Task.sleep(for: .milliseconds(300))
                    film = FigureFilm("figure-\(name)-on", from: self?.at ?? 0)
                }
            }
            if !Task.isCancelled { tell(false) }
        }
    }

    func stop() { run?.cancel(); run = nil }

    /// Shows each frame when it is due; true when it got to the end.
    private func play(_ film: FigureFilm, arriving: Bool, first: () -> Void) async -> Bool {
        let clock = ContinuousClock()
        var zero: ContinuousClock.Instant? = nil, last = -1.0
        while !Task.isCancelled {
            if paused {
                try? await Task.sleep(for: .milliseconds(200)); zero = nil; continue
            }
            guard let f = await film.next() else { break }
            if arriving, last < 0, !arrive { break }
            if Task.isCancelled { break }
            if let z = zero {
                let due = z + .seconds(f.time), late = clock.now - due
                // Far behind (a busy phone): carry on from here rather than race to catch up.
                if late > .milliseconds(160) { zero = clock.now - .seconds(f.time) } else if late < .zero { try? await clock.sleep(until: due, tolerance: .milliseconds(4)) }
            } else { zero = clock.now - .seconds(f.time) }
            if Task.isCancelled { break }
            let dots = arriving ? Float(min(1, max(0, (f.time - FigureFilm.arrival + 0.9) / 0.7))) : 1
            view.show(f.image, at: f.time, long: arriving ? FigureFilm.arrival : FigureFilm.breath, dotsIn: dots)
            if last < 0 {
                first()
                if !arriving, f.time < 0.1 { breathed() }
            }
            last = f.time
            if !arriving { at = f.time }
            #if DEBUG
            // -PMScreen frontarrive: held part way in, for a picture of it.
            if arriving, MotionShots.screen == "frontarrive", f.time > 1.6 { while !Task.isCancelled { try? await Task.sleep(for: .seconds(1)) } }
            #endif
        }
        await film.close()
        return last > (arriving ? FigureFilm.arrival : FigureFilm.breath) - 0.1
    }
}

/// The moving figure on Train's first screen. `on`: it may move now; off, it holds the frame it is on.
struct LiveFigure: UIViewRepresentable {
    let name: String
    let on: Bool, arriving: Bool
    let white: Bool
    let scale: CGFloat, left: CGFloat
    let dots: [FigureDot]
    let breathed: () -> Void
    let live: (Bool) -> Void

    func makeCoordinator() -> FigurePlayer { FigurePlayer() }
    func makeUIView(context: Context) -> FigureLayerView { context.coordinator.view }
    func updateUIView(_ v: FigureLayerView, context: Context) {
        let p = context.coordinator
        v.lay(scale: scale, left: left, white: white, spots: dots)
        p.paused = !on; p.arrive = arriving; p.breathed = breathed
        if on { p.start(name, arriving: arriving, live: live) }
    }
    static func dismantleUIView(_ v: FigureLayerView, coordinator: FigurePlayer) { coordinator.stop() }
}

import AVFoundation
import SwiftUI
import AppCore

/* SCAN A PACKET, in Log a meal: the camera in the sheet, the product found, how much of it, Add.
   Only the barcode's number leaves the phone (FoodCode), and only while this is open. */
struct BarcodeScan: View {
    let theme: Theme
    /// The meal to log.
    let add: (MealSheet.Meal) -> Void
    /// A product with no calories on record: its name goes in the form below.
    let byHand: (String) -> Void
    let close: () -> Void

    private enum Stage: Equatable { case camera, looking, found(FoodCode.Product), note(String), denied }
    @State private var stage: Stage = .camera
    @State private var grams = 0.0
    @State private var other = ""
    @State private var look: Task<Void, Never>? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("Scan a barcode".uppercased()).kicker().foregroundStyle(theme.dim)
                Spacer()
                Button { look?.cancel(); close() } label: { LinkLabel("Close").foregroundStyle(theme.ink) }.buttonStyle(.studio)
            }
            switch stage {
            case .camera:
                BarcodeCamera(found: { code in lookUp(code) }, failed: { stage = .note("The camera can\u{2019}t be used here. Type the meal instead.") })
                    .frame(height: 210).clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                    .overlay(Rectangle().fill(.white).frame(height: 1).padding(.horizontal, 36))
                    .padding(.top, 12)
                    .accessibilityElement().accessibilityLabel("Camera. Point it at a barcode.")
                small("Point it at the barcode.")
            case .looking:
                HStack(spacing: 10) { ProgressView().tint(theme.ink); Text("Looking it up").studio(15, 500).foregroundStyle(theme.ink) }.padding(.vertical, 22)
            case .found(let p): product(p)
            case .note(let n):
                Text(n).studio(15, 500).foregroundStyle(theme.ink).fixedSize(horizontal: false, vertical: true).padding(.top, 14)
                HStack(spacing: 8) {
                    PillButton(title: "Type it", theme: theme) { byHand("") }
                    Button { stage = .camera } label: { LinkLabel("Scan again").foregroundStyle(theme.ink).frame(height: 44).padding(.horizontal, 12).contentShape(Rectangle()) }.buttonStyle(.studio)
                }
                .padding(.top, 14)
            case .denied:
                Text("Uptempo can\u{2019}t use the camera. Allow it in iOS Settings.").studio(15, 500).foregroundStyle(theme.ink)
                    .fixedSize(horizontal: false, vertical: true).padding(.top, 14)
                PillButton(title: "Open Settings", theme: theme) { if let u = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(u) } }.padding(.top, 14)
            }
        }
        .padding(.top, 21)
        .task { await open() }
        .onDisappear { look?.cancel() }
    }

    @ViewBuilder private func product(_ p: FoodCode.Product) -> some View {
        Text(p.name).studio(26, 300, tracking: -0.78).foregroundStyle(theme.ink).fixedSize(horizontal: false, vertical: true).padding(.top, 14)
        Text(p.say(grams)).studio(15, 500).foregroundStyle(theme.ink).padding(.top, 6)
        if p.cal != nil {
            ChipFlow(spacing: 8) {
                ForEach(p.amounts, id: \.label) { a in
                    Button { grams = a.grams; other = ""; Haptics.play(.tick) } label: { ChipLabel(label: a.label, on: abs(grams - a.grams) < 0.5, theme: theme) }
                        .buttonStyle(.studio).accessibilityAddTraits(abs(grams - a.grams) < 0.5 ? .isSelected : [])
                }
            }
            .padding(.top, 14)
            HStack(spacing: 8) {
                TextField("", text: $other, prompt: Text("Other amount").foregroundColor(theme.ink.opacity(0.45)))
                    .keyboardType(.numberPad).font(Inter.font(17, 400)).foregroundStyle(theme.ink)
                    .onChange(of: other) { if let g = Double(other), g > 0 { grams = min(g, 5000) } }
                    .accessibilityLabel("Other amount in " + (p.unit == "ml" ? "millilitres" : "grams"))
                Text(p.unit).studio(15, 400).foregroundStyle(theme.dim)
            }
            .padding(.vertical, 12).overlay(alignment: .bottom) { Rectangle().fill(theme.line).frame(height: 1) }
            if let m = p.meal(grams) { PillButton(title: "Add " + groupedNumber(m.cal) + " cal", theme: theme, size: .wide) { add(m) }.padding(.top, 16) }
        } else {
            PillButton(title: "Add calories", theme: theme) { byHand(p.name) }.padding(.top, 14)
        }
        small("From Open Food Facts. Check it against the packet.")
    }

    private func small(_ t: String) -> some View { Text(t).studio(12, 400).foregroundStyle(theme.dim).padding(.top, 10) }

    private func open() async {
        #if DEBUG
        // -PMScreen mealscan: a made-up product, as found.
        if UserDefaults.standard.string(forKey: "PMScreen") == "mealscan" {
            show(.init(name: "Protein Yoghurt, Vanilla", cal: 60, p: 10, c: 4, f: 0.2, unit: "g", serving: 160, pack: 640)); return
        }
        #endif
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized: break
        case .notDetermined: if !(await AVCaptureDevice.requestAccess(for: .video)) { stage = .denied }
        default: stage = .denied
        }
    }
    private func show(_ p: FoodCode.Product) { grams = p.amounts.first?.grams ?? 100; other = ""; stage = .found(p) }

    private func lookUp(_ code: String) {
        guard stage == .camera, let url = FoodCode.url(code) else { return }
        stage = .looking
        Haptics.play(.success)
        look = Task { @MainActor in
            var r = URLRequest(url: url); r.timeoutInterval = 12
            // Nothing about you goes with it: no cookies, no account, and only the app's name.
            r.httpShouldHandleCookies = false
            r.setValue("Uptempo", forHTTPHeaderField: "User-Agent")
            let got = try? await FoodLookup.session.data(for: r)
            if Task.isCancelled { return }
            guard let (data, resp) = got else { stage = .note("No connection. Type the meal instead, or try again."); return }
            // An answer that says it is far bigger than a product's page is not read.
            if resp.expectedContentLength > FoodLookup.maxBytes { stage = .note("The food database didn\u{2019}t answer. Try again soon."); return }
            let status = (resp as? HTTPURLResponse)?.statusCode ?? 0
            switch FoodCode.read(data) {
            case .found(let p): show(p)
            case .unknown: stage = .note("Not in the food database. Type the meal instead.")
            case .unreadable: stage = .note(status == 404 ? "Not in the food database. Type the meal instead." : "The food database didn\u{2019}t answer. Try again soon.")
            }
        }
    }
}

/// The session a barcode is looked up with: its own, keeping nothing (no cookies, no cache) and saying only "Uptempo".
private enum FoodLookup {
    static let session: URLSession = {
        let c = URLSessionConfiguration.ephemeral
        c.httpCookieStorage = nil
        c.urlCache = nil
        c.httpAdditionalHeaders = ["User-Agent": "Uptempo"]
        return URLSession(configuration: c)
    }()
    static let maxBytes: Int64 = 2_000_000
}

/// The camera, looking for product barcodes; reports the first good one, once.
private struct BarcodeCamera: UIViewRepresentable {
    let found: (String) -> Void
    let failed: () -> Void

    func makeUIView(context: Context) -> Preview {
        let v = Preview(); v.backgroundColor = .black
        context.coordinator.start(v, found: found, failed: failed)
        return v
    }
    func updateUIView(_ v: Preview, context: Context) {}
    static func dismantleUIView(_ v: Preview, coordinator: Coordinator) { coordinator.stop() }
    func makeCoordinator() -> Coordinator { Coordinator() }

    final class Preview: UIView {
        override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
        var video: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer }
    }

    final class Coordinator: NSObject, AVCaptureMetadataOutputObjectsDelegate {
        private let session = AVCaptureSession()
        private let queue = DispatchQueue(label: "uptempo.barcode")
        private var found: ((String) -> Void)? = nil

        func start(_ v: Preview, found: @escaping (String) -> Void, failed: @escaping () -> Void) {
            self.found = found
            v.video.session = session; v.video.videoGravity = .resizeAspectFill
            // Not allowed yet: iOS asks once however many times this is called, and answers here.
            AVCaptureDevice.requestAccess(for: .video) { [self] ok in
              guard ok else { return }
              queue.async { [self] in
                let out = AVCaptureMetadataOutput()
                guard let cam = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back) ?? AVCaptureDevice.default(for: .video),
                      let input = try? AVCaptureDeviceInput(device: cam), session.canAddInput(input), session.canAddOutput(out) else {
                    DispatchQueue.main.async(execute: failed); return
                }
                session.addInput(input); session.addOutput(out)
                out.setMetadataObjectsDelegate(self, queue: .main)
                out.metadataObjectTypes = [.ean13, .ean8, .upce].filter(out.availableMetadataObjectTypes.contains)
                // A barcode is held close.
                if (try? cam.lockForConfiguration()) != nil {
                    if cam.isAutoFocusRangeRestrictionSupported { cam.autoFocusRangeRestriction = .near }
                    cam.unlockForConfiguration()
                }
                session.startRunning()
              }
            }
        }
        func stop() { found = nil; queue.async { [session] in if session.isRunning { session.stopRunning() } } }

        func metadataOutput(_ output: AVCaptureMetadataOutput, didOutput objects: [AVMetadataObject], from connection: AVCaptureConnection) {
            for case let o as AVMetadataMachineReadableCodeObject in objects {
                guard let raw = o.stringValue, let code = FoodCode.clean(raw, short: o.type == .upce), let f = found else { continue }
                found = nil; f(code); return
            }
        }
    }
}

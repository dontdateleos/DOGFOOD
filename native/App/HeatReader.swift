import SwiftUI
import AppCore
import CoreLocation
import WeatherKit

/* The next hours' "feels like", for a run on a hot day (AppCore HotRun). Off until it is turned on from the row
   under today's run, which is when the phone asks for a location: a rough one, used once an hour at most, given
   to Apple Weather and to no one else, and never kept. The whole of it waits on Info.plist's PMWeatherOn. */
@MainActor @Observable
final class HeatReader: NSObject, @preconcurrency CLLocationManagerDelegate {
    static let shared = HeatReader()
    private static let onKey = "pm.heatRuns"
    static var ready: Bool { (Bundle.main.object(forInfoDictionaryKey: "PMWeatherOn") as? Bool) == true }
    private static let shot = MotionShots.screen == "hotrun"

    private(set) var on = UserDefaults.standard.bool(forKey: HeatReader.onKey)
    private(set) var hours: [HotRun.Hour] = []
    @ObservationIgnored private var readAt = Date.distantPast
    @ObservationIgnored private var reading = false
    @ObservationIgnored private var turningOn = false
    @ObservationIgnored private weak var app: AppModel?
    @ObservationIgnored private lazy var manager: CLLocationManager = {
        let m = CLLocationManager(); m.desiredAccuracy = kCLLocationAccuracyReduced; m.delegate = self; return m
    }()

    /// The row under today's run.
    var offered: Bool { Self.ready && !Self.shot }

    func run(_ app: AppModel) -> HotRun? {
        if Self.shot { return HotRun.demo(day: app.day, records: app.records) }
        guard Self.ready, on, !SampleData.isOn(app.records) else { return nil }
        return HotRun.find(day: app.day, records: app.records, hours: hours, fahrenheit: Locale.current.measurementSystem == .us)
    }

    func toggle(_ app: AppModel) {
        self.app = app
        if on { set(false); hours = []; app.showToast("Hot days are no longer checked"); return }
        turningOn = true
        switch manager.authorizationStatus {
        case .notDetermined: manager.requestWhenInUseAuthorization()
        case .denied, .restricted: turningOn = false; app.showToast("Turn on Location for Uptempo in the iPhone\u{2019}s Settings")
        default: allowed()
        }
    }
    private func set(_ v: Bool) { on = v; UserDefaults.standard.set(v, forKey: Self.onKey) }
    private func allowed() {
        turningOn = false; set(true); readAt = .distantPast
        app?.showToast("On. A hot run is pointed out on its day")
        read()
    }

    /// The app opened, or Train with a run today: read again after an hour.
    func refresh(_ app: AppModel) {
        self.app = app
        guard Self.ready, on, !Self.shot, !SampleData.isOn(app.records), Date().timeIntervalSince(readAt) > 3600 else { return }
        read()
    }
    private func read() {
        guard !reading, [.authorizedWhenInUse, .authorizedAlways].contains(manager.authorizationStatus) else { return }
        reading = true
        manager.requestLocation()
    }

    func locationManagerDidChangeAuthorization(_ m: CLLocationManager) {
        guard turningOn else { return }
        switch m.authorizationStatus {
        case .authorizedWhenInUse, .authorizedAlways: allowed()
        case .denied, .restricted: turningOn = false
        default: break
        }
    }
    func locationManager(_ m: CLLocationManager, didUpdateLocations l: [CLLocation]) {
        guard let at = l.last else { reading = false; return }
        Task { @MainActor in
            defer { reading = false }
            guard let f = try? await WeatherService.shared.weather(for: at, including: .hourly) else { return }
            hours = f.forecast.prefix(48).map { .init(ms: $0.date.timeIntervalSince1970 * 1000, feels: $0.apparentTemperature.converted(to: .celsius).value) }
            readAt = Date()
        }
    }
    func locationManager(_ m: CLLocationManager, didFailWithError error: Error) { reading = false }
}

/// Under today's run: the heat, checked or not.
struct HeatRow: View {
    @Environment(AppModel.self) private var app
    let theme: Theme
    var body: some View {
        let h = HeatReader.shared
        VStack(spacing: 0) {
            Button { Haptics.play(.tap); h.toggle(app) } label: {
                HStack {
                    Text("Hot days").studio(16, 500)
                    Spacer()
                    Text(h.on ? "Checked" : "Check the weather").studio(14, 400).foregroundStyle(theme.dim)
                }
                .foregroundStyle(theme.ink).lineBox(56).contentShape(Rectangle())
            }
            .buttonStyle(.studio)
            .accessibilityHint(h.on ? "Stops checking" : "Uses your rough location to say when a run will be hot")
            Rule(theme: theme)
        }
        .onAppear { h.refresh(app) }
    }
}

/// Apple Weather is named, with its sources a tap away, wherever its figures are shown.
struct AppleWeatherCredit: View {
    let theme: Theme
    var body: some View {
        Link(destination: URL(string: "https://weatherkit.apple.com/legal-attribution.html")!) {
            Text("\u{F8FF} Weather").font(.system(size: 12, weight: .medium)).foregroundStyle(theme.dim).lineBox(36).tapArea(4)
        }
        .accessibilityLabel("Apple Weather, sources")
    }
}

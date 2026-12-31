import SwiftUI
import AppCore

/* Settings › Display › Appearance, as the current app's #appearanceGroup: Theme and Contour lines
   as select rows with a note under each, the native-only Haptics switch, and the studio intro's switch
   (kept on this phone: StudioIntro.key). Banner, Calm mode,
   Text size and High contrast are cut (docs/swift/CUTS.md #1 and #17). */
struct AppearancePage: View {
    @Environment(AppModel.self) private var app
    @AppStorage(StudioIntro.key) private var intro = true
    @AppStorage(FrontPage.onKey) private var front = true
    let topInset: CGFloat
    let back: () -> Void

    var body: some View {
        let theme = app.theme
        let s = SettingsScreen(records: app.records)
        BigPage(theme: theme, band: settingsBand, title: "Appearance", topInset: topInset, back: back) {
            VStack(alignment: .leading, spacing: 0) {
                Rule(theme: theme)
                select("Theme", [("white", "White"), ("black", "Studio Black")], theme.mode.rawValue, theme) { v in
                    app.themeOverride = nil; app.write([("studio:mode", .string(v))])
                }
                note("White or black pages. Colours stay the same.", theme)
                select("Contour lines", [("on", "On"), ("subtle", "Subtle"), ("off", "Off")], s.contours, theme) { v in
                    app.write([("studio:contours", .string(v))])
                }
                .padding(.top, 22)
                note("The fine map lines behind every screen.", theme)
                Button {
                    let on = !s.haptics
                    app.write([("settings:haptics", .string(on ? "on" : "off"))])
                    // The tick on the tap came before it was on, so a thud says it is.
                    if on { Haptics.enabled = true; Haptics.play(.thud) }
                } label: {
                    HStack(spacing: 18) {
                        TickCircle(on: s.haptics, theme: theme)
                        Text("Haptics \u{2014} feel taps and swipes").studio(15, 500, tracking: -0.3).lineLimit(1).minimumScaleFactor(0.8).foregroundStyle(theme.ink)
                        Spacer(minLength: 0)
                    }
                    .frame(height: 44).contentShape(Rectangle())
                }
                .buttonStyle(.studio).padding(.top, 19)
                .accessibilityAddTraits(s.haptics ? .isSelected : [])
                // The Thinkswim intro before the app's own opening (StudioSplash.swift).
                Button { intro.toggle() } label: {
                    HStack(spacing: 18) {
                        TickCircle(on: intro, theme: theme)
                        Text("Studio intro \u{2014} the Thinkswim opening at launch").studio(15, 500, tracking: -0.3).lineLimit(1).minimumScaleFactor(0.8).foregroundStyle(theme.ink)
                        Spacer(minLength: 0)
                    }
                    .frame(height: 44).contentShape(Rectangle())
                }
                .buttonStyle(.studio).padding(.top, 6)
                .accessibilityAddTraits(intro ? .isSelected : [])
                // The front page on a new day (FrontPageView.swift); the logo on Train opens it either way.
                Button { front.toggle() } label: {
                    HStack(spacing: 18) {
                        TickCircle(on: front, theme: theme)
                        Text("Front page \u{2014} first thing each day").studio(15, 500, tracking: -0.3).lineLimit(1).minimumScaleFactor(0.8).foregroundStyle(theme.ink)
                        Spacer(minLength: 0)
                    }
                    .frame(height: 44).contentShape(Rectangle())
                }
                .buttonStyle(.studio).padding(.top, 4)
                .accessibilityAddTraits(front ? .isSelected : [])
                // Only the moments whose section is on (Settings › Sections); with neither, no switch.
                if let label = Sections.momentsLabel(app.records) {
                Button {
                    app.write([(Moment.settingKey, .string(s.moments ? "off" : "on"))])
                } label: {
                    HStack(spacing: 18) {
                        TickCircle(on: s.moments, theme: theme)
                        Text(label).studio(15, 500, tracking: -0.3).lineLimit(1).minimumScaleFactor(0.8).foregroundStyle(theme.ink)
                        Spacer(minLength: 0)
                    }
                    .frame(height: 44).contentShape(Rectangle())
                }
                .buttonStyle(.studio).padding(.top, 4)
                .accessibilityAddTraits(s.moments ? .isSelected : [])
                }
            }
            .padding(.horizontal, gutter).padding(.top, 48)
        }
    }

    /// A label in capitals, then the value on a hairline with a chevron, as the web's select rows.
    private func select(_ label: String, _ opts: [(String, String)], _ now: String, _ theme: Theme, _ set: @escaping (String) -> Void) -> some View {
        HStack(spacing: 0) {
            Text(label.uppercased()).studio(11, 500, tracking: 1.32).foregroundStyle(theme.ink).frame(width: 122, alignment: .leading)
            Menu {
                ForEach(opts, id: \.0) { o in Button(o.1) { Haptics.play(.tick); set(o.0) } }
            } label: {
                VStack(spacing: 0) {
                    HStack {
                        Text(opts.first { $0.0 == now }?.1 ?? now).studio(16, 500).foregroundStyle(theme.ink)
                        Spacer()
                        Image(systemName: "chevron.down").font(.system(size: 11, weight: .bold)).foregroundStyle(theme.ink).accessibilityHidden(true)
                    }
                    .padding(.leading, 14).padding(.trailing, 4).frame(height: 47)
                    Rectangle().fill(theme.ink.opacity(0.3)).frame(height: 1)
                }
            }
            .accessibilityLabel(label).accessibilityValue(opts.first { $0.0 == now }?.1 ?? now)
        }
        .frame(height: 48)
    }

    private func note(_ t: String, _ theme: Theme) -> some View {
        Text(t).studio(14, 500).foregroundStyle(theme.ink).padding(.top, 18)
    }
}

import SwiftUI
import AppCore

/* Settings › Look: how the app looks and feels, shared with the Appearance page older links open. Theme and Contour lines
   as select rows with a note under each, the native-only Haptics switch, and the studio intro's switch
   (kept on this phone: StudioIntro.key). Banner, Calm mode,
   Text size and High contrast are cut (docs/swift/CUTS.md #1 and #17). */
struct AppearancePage: View {
    @Environment(AppModel.self) private var app
    let topInset: CGFloat
    let back: () -> Void

    var body: some View {
        let theme = app.theme
        BigPage(theme: theme, band: settingsBand, title: "Appearance", topInset: topInset, back: back) {
            AppearanceRows(theme: theme).padding(.horizontal, gutter).padding(.top, 48)
        }
    }
}

struct AppearanceRows: View {
    @Environment(AppModel.self) private var app
    @AppStorage(StudioIntro.key) private var intro = true
    let theme: Theme

    var body: some View {
        let s = SettingsScreen(records: app.records)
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
                tickRow("Haptics", "Feel taps and swipes", s.haptics) {
                    let on = !s.haptics
                    app.write([("settings:haptics", .string(on ? "on" : "off"))])
                    // The tick on the tap came before it was on, so a thud says it is.
                    if on { Haptics.enabled = true; Haptics.play(.thud) }
                }
                .padding(.top, 16)
                // The Thinkswim intro before the app's own opening (StudioSplash.swift).
                tickRow("Studio intro", "The Thinkswim opening at launch", intro) { intro.toggle() }
                // Only the moments whose section is on (Tabs shown); with neither, no switch.
                if let label = Sections.momentsLabel(app.records) {
                    tickRow("Full-screen moments", label, s.moments) {
                        app.write([(Moment.settingKey, .string(s.moments ? "off" : "on"))])
                    }
                }
            }
    }

    private func tickRow(_ title: String, _ sub: String, _ on: Bool, _ tap: @escaping () -> Void) -> some View {
        Button(action: tap) {
            HStack(spacing: 18) {
                TickCircle(on: on, theme: theme)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).studio(16, 500).foregroundStyle(theme.ink)
                    Text(sub).studio(13.5, 500).foregroundStyle(theme.dim)
                }
                Spacer(minLength: 0)
            }
            .padding(.vertical, 8).frame(minHeight: 60).contentShape(Rectangle())
        }
        .buttonStyle(.studio)
        .accessibilityLabel(voice(title, sub))
        .accessibilityAddTraits(on ? [.isSelected] : [])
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

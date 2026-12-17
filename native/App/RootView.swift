import SwiftUI
import AppCore

/* The frame every tab shares: the tab's band at the top (under the status bar too), the header
   (mark, date, tab number, settings), the screen, and the Studio tab bar: five words, the open
   one in the tab's colour with a dot under it. */
struct RootView: View {
    @Environment(AppModel.self) private var app

    var body: some View {
        let theme = app.theme
        GeometryReader { geo in
            ZStack(alignment: .bottom) {
                theme.paper.ignoresSafeArea()
                Group {
                    if app.settingsOpen {
                        SettingsView(topInset: geo.safeAreaInsets.top)
                    } else {
                        switch app.tab {
                        case .train: TrainView(topInset: geo.safeAreaInsets.top)
                        case .fuel: FuelView(topInset: geo.safeAreaInsets.top)
                        case .recover: RecoverView(topInset: geo.safeAreaInsets.top)
                        case .build: BuildView(topInset: geo.safeAreaInsets.top)
                        case .track: TrackView(topInset: geo.safeAreaInsets.top)
                        }
                    }
                }
                .ignoresSafeArea(edges: .top)
                TabBar(theme: theme, tab: app.tab) { app.settingsOpen = false; app.settingsPath = []; app.buildPage = nil; app.tab = $0 }
                if let s = app.sheet { SheetHost(sheet: s).transition(.move(edge: .bottom)) }
                if let t = app.toast {
                    HStack(spacing: 14) {
                        Text(t).studio(13, 500).foregroundStyle(theme.paper)
                        if let u = app.toastUndo {
                            Button { u(); app.toast = nil; app.toastUndo = nil } label: { Text("Undo").studio(13, 500).underline().foregroundStyle(theme.paper) }
                                .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 18).padding(.vertical, 11)
                    .background(Capsule().fill(theme.ink))
                    .padding(.bottom, 90)
                }
            }
            .ignoresSafeArea(edges: .bottom)
        }
        .preferredColorScheme(theme.mode == .black ? .dark : .light)
        .task {
            // Apple Health, once connected: read again each time the app opens.
            if let say = await HealthReader.shared.sync(app) { app.showToast(say) }
            // Account backup, when signed in: a pass each time the app opens.
            await app.backupRun()
        }
        .confirmationDialog("Back up to your account", isPresented: Binding(get: { app.cloudAsk != nil }, set: { if !$0 && app.cloudAsk != nil { app.cloudAsk = nil } }),
                            titleVisibility: .visible) {
            Button("Keep both (newest edit wins)") { Task { await app.answerCloudAsk(.merge) } }
            Button("Replace this phone with my account", role: .destructive) { Task { await app.answerCloudAsk(.account) } }
            Button("Replace my account with this phone", role: .destructive) { Task { await app.answerCloudAsk(.device) } }
            Button("Not now", role: .cancel) { Task { await app.answerCloudAsk(nil) } }
        } message: {
            let a = app.cloudAsk
            Text("Both this phone and your account already have data. This phone: \(a?.phone ?? 0) days and sessions. Your account: \(a?.account ?? 0) days and sessions. Settings \u{2192} Backup can export a file first.")
        }
        .fullScreenCover(isPresented: Binding(get: { app.logOpen }, set: { app.logOpen = $0 })) {
            LogSheetView().environment(app)
        }
    }
}

/// The band at the top of a tab: solid, then fading into the paper.
struct BandBackground: View {
    let color: Color
    let paper: Color
    /// Solid down to here, paper from `fadeEnd` on.
    let solidEnd: CGFloat
    let fadeEnd: CGFloat
    var body: some View {
        VStack(spacing: 0) {
            color.frame(height: solidEnd)
            LinearGradient(colors: [color, paper], startPoint: .top, endPoint: .bottom).frame(height: fadeEnd - solidEnd)
            Spacer(minLength: 0)
        }
    }
}

/// The row at the top of every tab: the mark, the date, the tab's number and name, settings.
struct TabHeader: View {
    @Environment(AppModel.self) private var app
    let theme: Theme
    let tab: Tab
    let dateLine: String
    /// On the full-strength band (the first run in Black): the date and tab number in dark ink, as
    /// the old app's setup screen has them; the mark stays light.
    var onBand = false
    var body: some View {
        let words = onBand ? Color(hex: 0x111111) : theme.ink
        ZStack(alignment: .topLeading) {
            LogoMark().fill(theme.ink).frame(width: 46, height: 28).offset(x: 20, y: 9)
            Text(dateLine.uppercased()).studio(11, 500, tracking: 0.99).foregroundStyle(words).offset(x: 80, y: 15)
            Text(tab.mark.uppercased()).studio(11, 500, tracking: 1.32).foregroundStyle(words)
                .frame(width: 228, alignment: .trailing).offset(x: 100, y: 12.5)
            Button { app.settingsPath = []; app.settingsOpen = true } label: {
                Circle().fill(theme.gear).frame(width: 34, height: 34)
                    .overlay(SlidersIcon().fill(Color.white).frame(width: 23, height: 23))
            }
            .buttonStyle(.plain)
            .offset(x: 342, y: 6)
        }
        .frame(width: 390, height: 58, alignment: .topLeading)
    }
}

struct TabBar: View {
    let theme: Theme
    let tab: Tab
    let pick: (Tab) -> Void
    var body: some View {
        VStack(spacing: 0) {
            Rectangle().fill(theme.navLine).frame(height: 1)
            HStack(spacing: 0) {
                ForEach(Tab.allCases) { t in
                    Button { pick(t) } label: {
                        VStack(spacing: 0) {
                            Text(t.label).studio(12, 500, tracking: 0.24)
                                .foregroundStyle(t == tab ? theme.accent(t) : theme.ink.opacity(0.45))
                                .padding(.top, 28)
                            Circle().fill(theme.ink).frame(width: 4.5, height: 4.5).padding(.top, 17)
                                .opacity(t == tab ? 1 : 0)
                            Spacer(minLength: 0)
                        }
                        .frame(maxWidth: .infinity)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 6)
        }
        .frame(height: 66)
        .background(theme.paper)
    }
}

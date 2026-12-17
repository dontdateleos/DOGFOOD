import SwiftUI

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
                    switch app.tab {
                    case .train: TrainView(topInset: geo.safeAreaInsets.top)
                    case .fuel: FuelView(topInset: geo.safeAreaInsets.top)
                    case .recover: RecoverView(topInset: geo.safeAreaInsets.top)
                    default: PlaceholderView(tab: app.tab, topInset: geo.safeAreaInsets.top)
                    }
                }
                .ignoresSafeArea(edges: .top)
                TabBar(theme: theme, tab: app.tab) { app.tab = $0 }
            }
            .ignoresSafeArea(edges: .bottom)
        }
        .preferredColorScheme(theme.mode == .black ? .dark : .light)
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
    let theme: Theme
    let tab: Tab
    let dateLine: String
    var body: some View {
        ZStack(alignment: .topLeading) {
            LogoMark().fill(theme.ink).frame(width: 46, height: 28).offset(x: 20, y: 9)
            Text(dateLine.uppercased()).studio(11, 500, tracking: 0.99).foregroundStyle(theme.ink).offset(x: 80, y: 15)
            Text(tab.mark.uppercased()).studio(11, 500, tracking: 1.32).foregroundStyle(theme.ink)
                .frame(width: 328 - 253 + 75, alignment: .leading).offset(x: 253, y: 12.5)
            Circle().fill(theme.gear).frame(width: 34, height: 34)
                .overlay(SlidersIcon().fill(Color.white).frame(width: 23, height: 23))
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

/// Tabs not built yet: the frame, the band and the tab's name.
struct PlaceholderView: View {
    @Environment(AppModel.self) private var app
    let tab: Tab
    let topInset: CGFloat
    var body: some View {
        let theme = app.theme
        ZStack(alignment: .topLeading) {
            BandBackground(color: theme.band(tab), paper: theme.paper, solidEnd: topInset + 192, fadeEnd: topInset + 377)
            VStack(alignment: .leading, spacing: 0) {
                TabHeader(theme: theme, tab: tab, dateLine: app.day.dateLine)
                Text(tab.label).studio(58, 300, tracking: -1.74).foregroundStyle(theme.title(tab))
                    .padding(.top, 105).padding(.leading, gutter - 2)
                Text("Not built in Swift yet.").studio(13, 500).foregroundStyle(theme.ink.opacity(0.88))
                    .padding(.top, 8).padding(.leading, gutter)
                Spacer()
            }
            .padding(.top, topInset)
        }
    }
}

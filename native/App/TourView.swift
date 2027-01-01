import SwiftUI
import AppCore

/* THE TOUR: three things on Train's own first screen, one at a time, once the first week is built (and again from
   Settings \u{203A} About): today's session, the plus, the numbers. Everything else is dimmed; Skip ends it. Then the first time each other
   tab is opened, one line about it (TabTip). Nothing is asked and nothing is saved but that it was seen, on this phone. */
enum TourSpot: Hashable { case lead, plus, figure }

extension AppModel {
    private static let tipsKey = "tour:tips"
    /// Once whatever covers Train (the subscription page, a greeting) has gone.
    func startTour(after seconds: Double = 0) {
        UserDefaults.standard.set([Tab.fuel, .recover, .build, .track].map(\.rawValue), forKey: Self.tipsKey)
        tourTips = Self.tipsLeft
        trainLead = false; trainWeekOpen = false; trainSwap = []; trainDay = nil
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(Int(seconds * 1000)))
            if tab == .train { withAnimation(.easeOut(duration: 0.3)) { tour = 0 } }
        }
    }
    func endTour() { withAnimation(.easeOut(duration: 0.25)) { tour = nil } }
    static var tipsLeft: [String] { UserDefaults.standard.stringArray(forKey: tipsKey) ?? [] }
    /// The room a tab's first screen leaves over the tab bar for the line about it.
    func tipRoom(_ t: Tab) -> CGFloat { tourTips.contains(t.rawValue) ? tipHeight + 10 : 0 }
    func sawTip(_ t: Tab) {
        withAnimation(.easeOut(duration: 0.2)) { tourTips.removeAll { $0 == t.rawValue } }
        UserDefaults.standard.set(tourTips, forKey: Self.tipsKey)
    }
    /// Train with nothing over it: where the tour can show.
    var tourClear: Bool {
        SubStore.shared.access.open && records["settings:disclaimer"] != nil || !askDisclaimer && SubStore.shared.access.open
    }
}

extension View {
    /// Where this is on the screen, for the tour to light up.
    func tourSpot(_ s: TourSpot, _ app: AppModel) -> some View {
        onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { app.tourSpots[s] = $0 }
    }
}

struct TourView: View {
    @Environment(AppModel.self) private var app
    let step: Int
    private static let words: [(title: String, line: String)] = [
        ("Your session", "Start opens it and walks you through each set. Tap its name to see what is in it."),
        ("Change anything", "The plus adds a run or a swim, or eases the week when you are unwell or away."),
        ("How you are", "Charge is how recovered you are, out of 100. On a low day the app suggests something easier. Tap any number for more."),
    ]
    var body: some View {
        let s = UIScreen.main.bounds.size, r = spot(s), w = Self.words[step], last = step == 2, above = r.minY > s.height * 0.5
        ZStack(alignment: .topLeading) {
            Color(hex: 0x0A0414).opacity(0.975)
                .mask { Rectangle().overlay(alignment: .topLeading) { RoundedRectangle(cornerRadius: step == 1 ? r.height / 2 : 0).frame(width: r.width, height: r.height).offset(x: r.minX, y: r.minY).blendMode(.destinationOut) }.compositingGroup() }
                .contentShape(Rectangle()).onTapGesture { next() }
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 0) {
                Text(w.title).studio(32, 300, tracking: -1.2).accessibilityAddTraits(.isHeader)
                Text((last && app.tourExample ? "An example. " : "") + w.line).studio(15.5, 500).lineSpacing(4).opacity(0.92).fixedSize(horizontal: false, vertical: true).padding(.top, 10)
                HStack(spacing: 24) {
                    Text("\(step + 1) of 3").studio(13, 500).opacity(0.75)
                    Spacer()
                    if !last { Button { Haptics.play(.tap); app.endTour() } label: { Text("Skip").studio(14, 500).opacity(0.85).tapArea(14) }.buttonStyle(.studio) }
                    Button { next() } label: { Text(last ? "Done" : "Next").studio(15, 500).tapArea(14) }.buttonStyle(.studio).accessibilityIdentifier("tour-next")
                }
                .padding(.top, 24)
            }
            .foregroundStyle(.white)
            .padding(.horizontal, gutter + 2)
            .frame(width: s.width, height: above ? r.minY - 30 : s.height - r.maxY - 30, alignment: above ? .bottomLeading : .topLeading)
            .offset(y: above ? 0 : r.maxY + 30)
            .id(step).transition(.opacity)
        }
        .frame(width: s.width, height: s.height, alignment: .topLeading)
        .ignoresSafeArea()
        .dynamicTypeSize(.large)
        .accessibilityElement(children: .contain).accessibilityAddTraits(.isModal)
    }

    private func next() {
        Haptics.play(.tap)
        if step < 2 { withAnimation(.easeOut(duration: 0.25)) { app.tour = step + 1 } } else { app.endTour() }
    }

    private func spot(_ s: CGSize) -> CGRect {
        switch step {
        case 0: let r = app.tourSpots[.lead] ?? CGRect(x: 0, y: s.height * 0.63, width: s.width, height: 66); return CGRect(x: 0, y: r.minY - 12, width: s.width, height: r.height + 24)
        case 1: return (app.tourSpots[.plus] ?? CGRect(x: s.width - 184, y: s.height * 0.64, width: 48, height: 48)).insetBy(dx: -9, dy: -9)
        // The headline, the numbers and the whole figure, down to the day's session.
        default: let r = app.tourSpots[.figure] ?? CGRect(x: 0, y: 47, width: s.width, height: s.height * 0.57); return CGRect(x: 0, y: r.minY + r.height * 0.085, width: s.width, height: r.height * 0.895)
        }
    }
}

/// One line about a tab, the first time it is opened after the tour.
struct TabTip: View {
    @Environment(AppModel.self) private var app
    let tab: Tab
    private static let words: [Tab: String] = [
        .fuel: "Type what you ate, like \u{201C}two eggs on toast\u{201D}. The app works out the numbers.",
        .recover: "Charge is how recovered you are, out of 100. It starts after three mornings with sleep.",
        .build: "Each tile is a session. Plan makes your week, and your goal and skills open from here.",
        .track: "Every session you log adds up here. Muscles shows which ones are short on sets.",
    ]
    var body: some View {
        HStack(alignment: .center, spacing: 16) {
            Text(Self.words[tab] ?? "").studio(14, 500).lineSpacing(3).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
            Button { Haptics.play(.tap); app.sawTip(tab) } label: { Text("Got it").studio(14, 500).fixedSize().tapArea(14) }.buttonStyle(.studio).accessibilityIdentifier("tip-done")
        }
        .foregroundStyle(.white).padding(.horizontal, 20).padding(.vertical, 18)
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Color(hex: 0x111111)))
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { app.tipHeight = $0 }
        .padding(.horizontal, 12)
        .accessibilityElement(children: .contain)
    }
}

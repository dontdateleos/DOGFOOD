import SwiftUI
import StoreKit
import AppCore

#if DEBUG
/// -PMScreen paywall: the locked paywall over Train with made-up prices (file scope, so any view can read it).
let paywallShot = UserDefaults.standard.string(forKey: "PMScreen") == "paywall"
#else
let paywallShot = false
#endif

/* The Uptempo paywall. The whole app is paid by subscription after a free trial, so it comes two
   ways: `.locked`, the gate (SubscriptionGate below) covering the app once the first run is done
   and there is no trial or subscription (not dismissible); and `.sheet`, opened from
   Settings › Subscription while StoreKit is still answering, with a back button.
   Annual is picked first with its saving; above the button, the trial, what it renews at and how
   to cancel (App Store guideline 3.1.2); Restore purchases, Redeem code, Terms and Privacy under
   it. While locked it also keeps the person's data theirs: Export my data, Delete account (when
   signed in), and Clear sample data in sample mode. Nothing is deleted or hidden by the gate.
   Words and sums from AppCore `Paywall`; who gets in from AppCore `AccessGate`; the products and
   purchases from SubStore. In the paywall screenshot (-PMScreen paywall, Debug only) it shows
   made-up Australian prices, since a simctl launch has no StoreKit configuration to read. */
struct PaywallView: View {
    enum Mode { case sheet, locked }
    @Environment(AppModel.self) private var app
    @Environment(\.openURL) private var openURL
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let mode: Mode
    var close: () -> Void = {}
    @State private var picked: String? = nil
    @State private var busy = false
    @State private var note: String? = nil
    @State private var confirmDelete = false

    private var store: SubStore { SubStore.shared }

    static var shot: Bool { paywallShot }

    /// Made-up plans for the screenshot: A$10 a month with a week free, A$80 a year with two.
    static var demoPlans: [SubPlan] {
        let style = Decimal.FormatStyle.Currency(code: "AUD", locale: Locale(identifier: "en_AU"))
        let f: (Decimal) -> String = { style.format($0) }
        let m = SubPlan(id: SubProducts.monthly, price: Decimal(string: "10.00")!, period: SubPeriod(1, .month), trial: SubPeriod(1, .week), eligible: true, format: f)
        let a = SubPlan(id: SubProducts.annual, price: Decimal(string: "80.00")!, period: SubPeriod(1, .year), trial: SubPeriod(2, .week), eligible: true, format: f)
        return [m, a]
    }

    private var plans: [SubPlan] { Self.shot ? Self.demoPlans : store.plans }
    private var model: Paywall { Paywall(plans: plans, selected: picked) }

    var body: some View {
        let theme = app.theme
        Group {
            if mode == .locked {
                LockedPage(theme: theme) { content(theme) }
            } else {
                SheetPage(theme: theme, band: Tab.train.band, title: Paywall.title, back: close, swipeBack: false) { content(theme) }
            }
        }
        .task { await loadIfNeeded() }
        .confirmationDialog("Delete your account?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete account", role: .destructive) { deleteAccount() }
        } message: { Text("This permanently deletes your account and every backup of your data on our server. The data on this phone is not touched.") }
    }

    private func content(_ theme: Theme) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            header(theme)
            if plans.isEmpty { emptyState(theme) } else { purchase(model, theme) }
            links(theme)
            if mode == .locked { yourData(theme) }
        }
        .padding(.horizontal, gutter)
    }

    private func loadIfNeeded() async {
        if Self.shot || !store.products.isEmpty { return }
        await store.load()
    }

    // MARK: parts

    /// Locked: "Start your free trial" while this Apple ID can still have one, "has ended" once used.
    private var tagline: String {
        guard mode == .locked, !plans.isEmpty else { return Paywall.tagline }
        return plans.contains { $0.trialNow != nil } ? Paywall.startTagline : Paywall.lockedTagline
    }

    private func header(_ theme: Theme) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(tagline).studio(20, 300).foregroundStyle(theme.ink).fixedSize(horizontal: false, vertical: true)
            ForEach(Paywall.features, id: \.self) { f in featureRow(f, theme) }
        }
        .padding(.top, 18).padding(.bottom, 22)
    }

    private func featureRow(_ f: String, _ theme: Theme) -> some View {
        HStack(alignment: .top, spacing: 10) {
            TickCircle(on: true, theme: theme, size: 16).padding(.top, 1)
            Text(f).studio(14, 400).foregroundStyle(theme.ink).fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }

    private func purchase(_ m: Paywall, _ theme: Theme) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(spacing: 10) {
                ForEach(m.options, id: \.id) { o in optionRow(o, theme) }
            }
            VStack(alignment: .leading, spacing: 6) {
                ForEach(m.terms, id: \.self) { t in termLine(t, theme) }
            }
            .padding(.top, 18)
            PillButton(title: buttonTitle(m), theme: theme, size: .wide) { buy(m.selectedID) }
                .disabled(busy || Self.shot)
                .padding(.top, 16)
            if let n = note { noteLine(n, theme) }
        }
    }

    private func noteLine(_ n: String, _ theme: Theme) -> some View {
        Text(n).studio(13, 400).foregroundStyle(theme.ink).padding(.top, 10).fixedSize(horizontal: false, vertical: true)
    }

    private func buttonTitle(_ m: Paywall) -> String { busy ? "One moment\u{2026}" : m.button }

    private func termLine(_ t: String, _ theme: Theme) -> some View {
        Text(t).studio(12, 400).foregroundStyle(theme.dim).fixedSize(horizontal: false, vertical: true)
    }

    private func optionRow(_ o: Paywall.Option, _ theme: Theme) -> some View {
        Button { pick(o.id) } label: { optionLabel(o, theme) }
            .buttonStyle(.studio)
            .accessibilityElement(children: .ignore)
            .accessibilityAddTraits(.isButton)
            .accessibilityLabel(optionVoice(o))
            .accessibilityAddTraits(optionTraits(o))
    }

    private func optionVoice(_ o: Paywall.Option) -> String { voice(o.title, o.price, o.detail, o.badge, o.trial) }

    private func optionTraits(_ o: Paywall.Option) -> AccessibilityTraits { o.selected ? [.isButton, .isSelected] : .isButton }

    private func optionLabel(_ o: Paywall.Option, _ theme: Theme) -> some View {
        HStack(alignment: .top, spacing: 12) {
            TickCircle(on: o.selected, theme: theme, size: 22).padding(.top, 2)
            VStack(alignment: .leading, spacing: 4) {
                optionTop(o, theme)
                Text(o.detail).studio(13, 400).opacity(0.78)
                if let t = o.trial { Text(t).studio(13, 500) }
            }
        }
        .foregroundStyle(theme.ink)
        .padding(16)
        .background(optionBox(o.selected, theme))
        .contentShape(Rectangle())
    }

    private func optionTop(_ o: Paywall.Option, _ theme: Theme) -> some View {
        let title = Text(o.title.uppercased()).studio(12, 500, tracking: 1.0).lineLimit(1).fixedSize()
        let price = Text(o.price).studio(16, 500).lineLimit(1).fixedSize()
        // At large text the saving goes under the name, so the price stays on one line.
        return ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) {
                title
                if let b = o.badge { badge(b, theme) }
                Spacer(minLength: 0)
                price
            }
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) { title; Spacer(minLength: 0); price }
                if let b = o.badge { badge(b, theme) }
            }
        }
    }

    private func optionBox(_ selected: Bool, _ theme: Theme) -> some View {
        RoundedRectangle(cornerRadius: 14).strokeBorder(selected ? theme.ink : theme.line, lineWidth: selected ? 2 : 1)
    }

    private func badge(_ text: String, _ theme: Theme) -> some View {
        Text(text.uppercased()).studio(10, 500, tracking: 0.8).lineLimit(1).fixedSize().foregroundStyle(theme.paper)
            .padding(.horizontal, 8).padding(.vertical, 3)
            .background(Capsule().fill(theme.ink))
    }

    private var loadFailed: Bool { store.loadFailed && !store.loading }

    private func emptyState(_ theme: Theme) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            // Nothing to show yet (loading, or the App Store could not be reached): the app's head, waiting.
            BlinkHead(theme: theme, size: 56)
            Text(emptyText).studio(14, 400).foregroundStyle(theme.ink).fixedSize(horizontal: false, vertical: true)
            if loadFailed {
                PillButton(title: "Try again", theme: theme) { retry() }
            }
            if let n = note { noteLine(n, theme) }
        }
        .padding(.vertical, 12)
    }

    private var emptyText: String {
        loadFailed ? "The plans couldn\u{2019}t load from the App Store. Check your connection and try again." : "Loading plans\u{2026}"
    }

    private func links(_ theme: Theme) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 18) {
                SubLink(title: "Restore purchases", theme: theme) { restore() }
                SubLink(title: "Redeem code", theme: theme) { redeem() }
            }
            HStack(spacing: 18) {
                SubLink(title: "Terms", theme: theme) { openLink(Paywall.termsURL) }
                SubLink(title: "Privacy", theme: theme) { openLink(Paywall.privacyURL) }
            }
        }
        .padding(.top, 20)
    }

    /// Locked: the person's data stays theirs (export, account deletion; sample mode can clear).
    private func yourData(_ theme: Theme) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Rule(theme: theme).padding(.bottom, 14)
            Text(Paywall.keepLine).studio(13, 400).foregroundStyle(theme.dim).fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 18) {
                SubLink(title: "Export my data", theme: theme) { export() }
                if AppModel.backupOn && SyncClient.shared.session != nil {
                    SubLink(title: "Delete account", theme: theme) { confirmDelete = true }
                }
            }
            if app.sampleOn {
                SubLink(title: "Clear sample data", theme: theme) { app.askClear = true }
            }
        }
        .padding(.top, 24)
    }

    // MARK: actions

    private func pick(_ id: String) {
        if reduceMotion { picked = id } else { withAnimation(.easeOut(duration: 0.2)) { picked = id } }
    }

    private func openLink(_ s: String) {
        if let u = URL(string: s) { openURL(u) }
    }

    private func retry() { Task { await store.load() } }

    private func redeem() { Task { await store.redeemCode() } }

    private func buy(_ id: String) {
        guard !busy else { return }
        busy = true; note = nil
        Task {
            let r = await store.buy(id)
            busy = false
            finish(SubWords.bought(r))
        }
    }

    private func restore() {
        guard !busy else { return }
        busy = true; note = nil
        Task {
            let r = await store.restore()
            busy = false
            finish(SubWords.restored(r))
        }
    }

    /// Done: the sheet closes (the gate lifts by itself once the entitlement is read).
    private func finish(_ words: (text: String?, done: Bool)) {
        note = words.text
        if words.done && mode == .sheet { close() }
    }

    private func export() {
        // The share sheet, as Settings › Backup & data's Export all data.
        guard let d = app.exportData() else { note = "Couldn\u{2019}t make the export. Try again."; return }
        ShareSheet.share(d, filename: "uptempo-backup-\(app.day.today).json") { saved in
            if saved { app.lastExportMs = app.day.nowMs; note = "Backup saved" }
            else { note = "Not saved as a file: tap Export again and choose Save to Files" }
        }
    }

    private func deleteAccount() {
        Task {
            do { try await SyncClient.shared.deleteAccount(); app.coachForget(); note = "Account deleted. The data on this phone is not touched." }
            catch { note = (error as? SyncError)?.text ?? "Couldn\u{2019}t delete the account. Check your connection and try again." }
        }
    }
}

/// What the person reads after a purchase or a restore: never StoreKit's own error text.
enum SubWords {
    static func bought(_ r: SubStore.Outcome) -> (text: String?, done: Bool) {
        switch r {
        case .done: return ("Welcome to Uptempo.", true)
        case .cancelled: return ("Purchase cancelled. You haven\u{2019}t been charged.", false)
        case .pending: return ("Waiting for approval. Uptempo opens once it\u{2019}s approved.", false)
        case .nothing: return (nil, false)
        case .failed(let why): return (why, false)
        }
    }

    static func restored(_ r: SubStore.Outcome) -> (text: String?, done: Bool) {
        switch r {
        case .done: return ("Subscription restored.", true)
        case .cancelled: return ("Restore cancelled.", false)
        case .pending: return ("Waiting for approval. Uptempo opens once it\u{2019}s approved.", false)
        case .nothing: return ("Nothing to restore. No Uptempo subscription was found for this Apple ID.", false)
        case .failed(let why): return (why, false)
        }
    }
}

/// An underlined link on the paywall and the Subscription page (44 pt tall).
struct SubLink: View {
    let title: String
    let theme: Theme
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Text(title).studio(13, 500).underline().foregroundStyle(theme.ink).frame(minHeight: 44).contentShape(Rectangle())
        }
        .buttonStyle(.studio)
        .accessibilityLabel(title)
        .accessibilityAddTraits(.isLink)
    }
}

/// The locked paywall's page: SheetPage's band and title without the back button.
private struct LockedPage<Content: View>: View {
    let theme: Theme
    @ViewBuilder let content: () -> Content
    var body: some View {
        GeometryReader { geo in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Text(Paywall.title).studio(34, 300, tracking: -1.7).foregroundStyle(theme.on(.train).ink)
                        .padding(.leading, gutter + 1).padding(.top, 34)
                        .accessibilityAddTraits(.isHeader)
                        .bandTop(theme.band(.train), paper: theme.paper, inset: geo.safeAreaInsets.top)
                        .padding(.bottom, 24)
                    content()
                    Spacer(minLength: 28)
                    Colophon(theme: theme).padding(.bottom, 40)
                }
                .frame(minHeight: geo.size.height, alignment: .top)
            }
            .scrollIndicators(.hidden)
        }
        .background(theme.paper.ignoresSafeArea())
    }
}

/* The gate, over RootView: once the first run is done (Onboarding.isSetUp; sample data counts),
   the locked paywall covers everything while AccessGate says no. Never during the first run, so
   people see what they're getting first. VoiceOver stays on the paywall (.isModal). */
struct SubscriptionGate: View {
    @Environment(AppModel.self) private var app
    @Environment(\.accessibilityReduceMotion) private var reduce

    private var shut: Bool { Onboarding.isSetUp(app.records) && !SubStore.shared.access.open }

    var body: some View {
        ZStack {
            if shut {
                PaywallView(mode: .locked)
                    .accessibilityAddTraits(.isModal)
                    .transition(reduce ? AnyTransition.identity : AnyTransition.opacity)
            }
        }
        .animation(reduce ? nil : Animation.easeOut(duration: 0.25), value: shut)
    }
}

/* Settings › Subscription: the status ("Free trial · ends 27 Dec", "Renews 12 Jan", "Ends 12 Jan",
   "Not subscribed"), Manage (Apple's manage-subscriptions sheet: change plan or cancel) or
   Subscribe (the paywall, for the moments the gate is open without a subscription: StoreKit still
   answering, or a renewal on its way), Restore purchases and Redeem code. */
struct SubscriptionPage: View {
    @Environment(AppModel.self) private var app
    let topInset: CGFloat
    let back: () -> Void
    @State private var paywall = false
    @State private var manage = false
    @State private var busy = false
    @State private var note: String? = nil

    private var store: SubStore { SubStore.shared }

    static func line(_ store: SubStore, timeZone: TimeZone) -> String {
        store.checking ? "Checking\u{2026}" : store.status.text(timeZone: timeZone)
    }

    var body: some View {
        let theme = app.theme
        BigPage(theme: theme, band: settingsBand, title: "Subscription", topInset: topInset, back: back) {
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Text("Status").studio(14, 400)
                    Spacer()
                    Text(Self.line(store, timeZone: app.day.timeZone)).studio(14, 500)
                }
                .foregroundStyle(theme.ink)
                .accessibilityElement(children: .combine)
                if store.isSubscribed {
                    PillButton(title: "Manage", theme: theme) { manage = true }.padding(.top, 18)
                    Text("Change plan or cancel in your App Store subscriptions.").studio(13, 400).foregroundStyle(theme.dim)
                        .fixedSize(horizontal: false, vertical: true).padding(.top, 10)
                } else {
                    PillButton(title: "Subscribe", theme: theme) { paywall = true }.padding(.top, 18)
                }
                HStack(spacing: 18) {
                    SubLink(title: "Restore purchases", theme: theme) { restore() }
                    SubLink(title: "Redeem code", theme: theme) { Task { await store.redeemCode() } }
                }
                .padding(.top, 14)
                if let n = note {
                    Text(n).studio(13, 400).foregroundStyle(theme.ink).fixedSize(horizontal: false, vertical: true).padding(.top, 6)
                }
            }
            .padding(.horizontal, gutter).padding(.top, 48)
        }
        .fullScreenCover(isPresented: $paywall) {
            PaywallView(mode: .sheet, close: { paywall = false })
                .environment(app)
                .modifier(RootType(forced: app.largeTextDemo))
        }
        .manageSubscriptionsSheet(isPresented: $manage)
    }

    private func restore() {
        guard !busy else { return }
        busy = true; note = nil
        Task {
            let r = await store.restore()
            busy = false
            note = SubWords.restored(r).text
        }
    }
}

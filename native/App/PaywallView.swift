import SwiftUI
import StoreKit
import AppCore

#if DEBUG
/// -PMScreen paywall: the paywall opens over Settings with made-up prices (file scope, so any view can read it).
let paywallShot = UserDefaults.standard.string(forKey: "PMScreen") == "paywall"
#else
let paywallShot = false
#endif

/* Uptempo Plus's paywall (opened from Settings › Uptempo Plus). Annual is picked first with its
   saving; above the button, the trial, what it renews at and how to cancel (App Store guideline
   3.1.2); Restore purchases, Redeem code, Terms and Privacy under it. Words and sums from AppCore
   `Paywall`; the products and purchases from PlusStore. In the paywall screenshot (-PMScreen
   paywall, Debug only) it shows made-up Australian prices, since a simctl launch has no StoreKit
   configuration to read products from. */
struct PaywallView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.openURL) private var openURL
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let close: () -> Void
    @State private var picked: String? = nil
    @State private var busy = false
    @State private var note: String? = nil

    private var store: PlusStore { PlusStore.shared }

    static var shot: Bool { paywallShot }

    /// Made-up plans for the screenshot: A$14.99 a month with a week free, A$119.99 a year with two.
    static var demoPlans: [PlusPlan] {
        let style = Decimal.FormatStyle.Currency(code: "AUD", locale: Locale(identifier: "en_AU"))
        let f: (Decimal) -> String = { style.format($0) }
        let m = PlusPlan(id: PlusProducts.monthly, price: Decimal(string: "14.99")!, period: PlusPeriod(1, .month), trial: PlusPeriod(1, .week), eligible: true, format: f)
        let a = PlusPlan(id: PlusProducts.annual, price: Decimal(string: "119.99")!, period: PlusPeriod(1, .year), trial: PlusPeriod(2, .week), eligible: true, format: f)
        return [m, a]
    }

    private var plans: [PlusPlan] { Self.shot ? Self.demoPlans : store.plans }
    private var model: Paywall { Paywall(plans: plans, selected: picked) }

    var body: some View {
        let theme = app.theme
        SheetPage(theme: theme, band: settingsBand, title: Paywall.title, back: close) {
            VStack(alignment: .leading, spacing: 0) {
                header(theme)
                if plans.isEmpty { emptyState(theme) } else { purchase(model, theme) }
                links(theme)
            }
            .padding(.horizontal, gutter)
        }
        .task { await loadIfNeeded() }
    }

    private func loadIfNeeded() async {
        if Self.shot || !store.products.isEmpty { return }
        await store.load()
    }

    // MARK: parts

    private func header(_ theme: Theme) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(Paywall.tagline).studio(20, 300).foregroundStyle(theme.ink).fixedSize(horizontal: false, vertical: true)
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
            PillButton(title: buttonTitle(m), theme: theme, height: 50, size: 12, fullWidth: true) { buy(m.selectedID) }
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
        HStack(spacing: 8) {
            Text(o.title.uppercased()).studio(12, 500, tracking: 1.0)
            if let b = o.badge { badge(b, theme) }
            Spacer(minLength: 0)
            Text(o.price).studio(16, 500)
        }
    }

    private func optionBox(_ selected: Bool, _ theme: Theme) -> some View {
        RoundedRectangle(cornerRadius: 14).strokeBorder(selected ? theme.ink : theme.line, lineWidth: selected ? 2 : 1)
    }

    private func badge(_ text: String, _ theme: Theme) -> some View {
        Text(text.uppercased()).studio(10, 500, tracking: 0.8).foregroundStyle(theme.paper)
            .padding(.horizontal, 8).padding(.vertical, 3)
            .background(Capsule().fill(theme.ink))
    }

    private var loadFailed: Bool { store.loadFailed && !store.loading }

    private func emptyState(_ theme: Theme) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(emptyText).studio(14, 400).foregroundStyle(theme.ink).fixedSize(horizontal: false, vertical: true)
            if loadFailed {
                PillButton(title: "Try again", theme: theme) { retry() }
            }
        }
        .padding(.vertical, 12)
    }

    private var emptyText: String {
        loadFailed ? "The plans couldn\u{2019}t load from the App Store. Check your connection and try again." : "Loading plans\u{2026}"
    }

    private func links(_ theme: Theme) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 18) {
                linkButton("Restore purchases", theme) { restore() }
                linkButton("Redeem code", theme) { redeem() }
            }
            HStack(spacing: 18) {
                linkButton("Terms", theme) { openLink(Paywall.termsURL) }
                linkButton("Privacy", theme) { openLink(Paywall.privacyURL) }
            }
        }
        .padding(.top, 20)
    }

    private func linkButton(_ title: String, _ theme: Theme, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).studio(13, 500).underline().foregroundStyle(theme.ink).frame(minHeight: 44)
        }
        .buttonStyle(.studio)
        .accessibilityLabel(title)
        .accessibilityAddTraits(.isLink)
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
            finish(r, success: "Welcome to Uptempo Plus.")
        }
    }

    private func restore() {
        guard !busy else { return }
        busy = true; note = nil
        Task {
            let r = await store.restore()
            busy = false
            finish(r, success: "Uptempo Plus restored.")
        }
    }

    private func finish(_ r: PlusStore.Outcome, success: String) {
        switch r {
        case .done: note = success; close()
        case .cancelled: note = nil
        case .pending: note = "Waiting for approval. Plus turns on once it\u{2019}s approved."
        case .failed(let why): note = why
        }
    }
}

/* Settings' one row for Plus: "Not subscribed" opens the paywall, "Active · renews 12 Jan" opens
   Apple's manage-subscription sheet. Its own file so Settings carries a single line for it. */
struct PlusSettingsRow: View {
    @Environment(AppModel.self) private var app
    let theme: Theme
    @State private var paywall = paywallShot
    @State private var manage = false

    private var store: PlusStore { PlusStore.shared }
    private var line: String { store.status.text(timeZone: app.day.timeZone) }

    var body: some View {
        ChevronRow(theme: theme, title: "Uptempo Plus", sub: line, height: 64, subWeight: 500, lift: 4) { tapped() }
            .fullScreenCover(isPresented: $paywall) { cover() }
            .manageSubscriptionsSheet(isPresented: $manage)
    }

    private func tapped() { if store.isPlus { manage = true } else { paywall = true } }

    private func cover() -> some View {
        PaywallView(close: { paywall = false })
            .environment(app)
            .modifier(RootType(forced: app.largeTextDemo))
    }
}

import SwiftUI
import AppCore

/* The old app's wheel picker (#wheelPickerSheet): a sheet with the field's name, a column of
   values 44 pt a row with the picked one between two hairlines and the unit beside it, a tick
   per row passed once a finger has moved it, and the value going back into the field when the
   sheet closes (by the × or by swiping it away), if it was turned at all. The values are AppCore's Wheel.
   A weight's wheel also takes a typed number (Type it), for one between its steps. */

struct WheelRequest: Identifiable {
    let id = UUID()
    let wheel: Wheel
    let field: String
    let commit: (String) -> Void
}

struct WheelPickerSheet: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    let request: WheelRequest
    @State private var sel: Int?
    @State private var touched = false
    private let rowH: CGFloat = 44
    /// The number typed instead; nil while the wheel is up.
    @State private var typed: String?
    @FocusState private var typing: Bool

    var body: some View {
        let theme = app.theme, w = request.wheel
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(w.title).studio(30, 300, tracking: -1.5).foregroundStyle(theme.on(.train).ink).accessibilityAddTraits(.isHeader)
                Spacer()
                if w.typedMax != nil {
                    Button { typed == nil ? startTyping() : backToWheel() } label: {
                        Text((typed == nil ? "Type it" : "Wheel").uppercased()).studio(11, 500, tracking: 0.6).underline()
                            .foregroundStyle(theme.on(.train).ink).frame(minHeight: 44).padding(.horizontal, 10).contentShape(Rectangle())
                    }
                    .buttonStyle(.studio)
                    .accessibilityLabel(typed == nil ? "Type it" : "Back to the wheel")
                }
                CloseButton(theme: theme.on(.train)) { dismiss() }
            }
            .padding(.horizontal, gutter).padding(.top, 22).padding(.bottom, 14)
            .bandTop(theme.band(.train), paper: theme.paper, foot: 0, fade: 36)
            .zIndex(1)
            if typed != nil { typeBox(w, theme) } else {
            ZStack {
                ScrollView(.vertical) {
                    LazyVStack(spacing: 0) {
                        ForEach(0..<w.count, id: \.self) { i in
                            Text(w.label(i)).studio(21, 500).foregroundStyle(theme.ink)
                                .frame(maxWidth: .infinity).frame(height: rowH)
                                .contentShape(Rectangle())
                                .onTapGesture { touched = true; withAnimation(.easeOut(duration: 0.2)) { sel = i } }
                                .id(i)
                        }
                    }
                    .scrollTargetLayout()
                }
                .scrollIndicators(.hidden)
                .scrollTargetBehavior(.viewAligned)
                .contentMargins(.vertical, rowH * 2, for: .scrollContent)
                .scrollPosition(id: $sel, anchor: .center)
                .simultaneousGesture(DragGesture(minimumDistance: 2).onChanged { _ in touched = true })
                // Rows further from the band fade, as the old wheel's.
                .mask(LinearGradient(stops: [.init(color: .black.opacity(0.3), location: 0), .init(color: .black, location: 0.3),
                                             .init(color: .black, location: 0.7), .init(color: .black.opacity(0.3), location: 1)],
                                     startPoint: .top, endPoint: .bottom))
                // The band: two hairlines round the picked row, the unit to its right.
                VStack(spacing: 0) {
                    Rule(theme: theme)
                    // Its left edge 42 pt right of the middle, clear of the widest number ("107.5").
                    Text(w.unit.uppercased()).kicker().foregroundStyle(theme.ink).lineLimit(1)
                        .frame(width: 90, alignment: .leading).offset(x: 42 + 45)
                        .frame(maxWidth: .infinity).frame(height: rowH - 2)
                    Rule(theme: theme)
                }
                .padding(.horizontal, 2)
                .allowsHitTesting(false)
            }
            .frame(height: rowH * 5)
            .clipped()
            // VoiceOver: the wheel is one adjustable control (swipe up or down to change it).
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(w.title)
            .accessibilityValue(sel.map { w.label($0) + (w.unit.isEmpty ? "" : " " + w.unit) } ?? "")
            .accessibilityAdjustableAction { dir in
                let i = sel ?? w.start(request.field)
                touched = true
                sel = dir == .increment ? min(w.count - 1, i + 1) : max(0, i - 1)
            }
            .padding(.horizontal, gutter).padding(.top, 36)
            }
            Spacer(minLength: 0)
        }
        .background(theme.paper)
        .onAppear {
            sel = w.start(request.field)
            #if DEBUG
            // -PMScreen logtype: a weight between the steps, typed.
            if MotionShots.screen == "logtype" { startTyping(); typed = "41.3" }
            #endif
        }
        .onChange(of: sel) { _, _ in if touched { Haptics.play(.tick) } }
        // Opened and closed untouched, it changes nothing (an empty box stays empty).
        .onDisappear {
            if let t = typed { if let v = w.typed(t) { request.commit(v) } }
            else if touched, let i = sel { request.commit(w.fieldText(i)) }
        }
    }

    private func startTyping() {
        Haptics.play(.tap)
        // Turned first, it starts from there; else from the field as it was.
        typed = touched ? sel.map { request.wheel.fieldText($0) } ?? request.field : request.field
        Task { @MainActor in typing = true }
    }
    private func backToWheel() {
        Haptics.play(.tap)
        if let t = typed, let v = request.wheel.typed(t), v != request.field { sel = request.wheel.start(v); touched = true }
        typed = nil
    }

    /// The number, large, its unit beside it, and the button that takes it.
    private func typeBox(_ w: Wheel, _ theme: Theme) -> some View {
        let v = typed.flatMap { w.typed($0) }
        return VStack(spacing: 18) {
            HStack(alignment: .lastTextBaseline, spacing: 6) {
                TextField("", text: Binding(get: { typed ?? "" }, set: { typed = $0 }), prompt: Text("0").foregroundStyle(theme.ink.opacity(0.3)))
                    .font(Inter.font(46, 300)).foregroundStyle(theme.ink).tint(theme.ink).multilineTextAlignment(.center)
                    .keyboardType(.decimalPad).focused($typing)
                    .frame(width: 170, height: 58)
                    .background(RoundedRectangle(cornerRadius: 12).fill(theme.field))
                    .accessibilityLabel(w.title).accessibilityIdentifier("wheel-typed")
                Text(w.unit).studio(15, 500).foregroundStyle(theme.ink).opacity(0.6)
            }
            PillButton(title: v.map { "Use \($0) \(w.unit)" } ?? "Use it", theme: theme, size: .wide) { dismiss() }
                .disabled(v == nil).opacity(v == nil ? 0.4 : 1)
        }
        .padding(.horizontal, gutter).padding(.top, 56)   // clear of the header's 36 pt fade
    }
}

extension View {
    /// Presents the wheel for a request, at the old sheet's height.
    func wheelPicker(_ request: Binding<WheelRequest?>) -> some View {
        sheet(item: request) { r in
            WheelPickerSheet(request: r)
                .presentationDetents([.height(400)])
                .presentationDragIndicator(.hidden)
                .presentationCornerRadius(0)
        }
    }
}

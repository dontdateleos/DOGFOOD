import SwiftUI
import AppCore

/* The old app's wheel picker (#wheelPickerSheet): a sheet with the field's name, a column of
   values 44 pt a row with the picked one between two hairlines and the unit beside it, a tick
   per row passed once a finger has moved it, and the value going back into the field when the
   sheet closes (by the × or by swiping it away). The values are AppCore's Wheel. */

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

    var body: some View {
        let theme = app.theme.on(.train), w = request.wheel
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(w.title).studio(30, 300, tracking: -1.5).foregroundStyle(theme.ink).accessibilityAddTraits(.isHeader)
                Spacer()
                CloseButton(theme: theme) { dismiss() }
            }
            .padding(.horizontal, gutter).padding(.top, 22).padding(.bottom, 14)
            .zIndex(1)
            Rule(theme: theme)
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
            Spacer(minLength: 0)
        }
        .background(alignment: .top) {
            VStack(spacing: 0) {
                theme.band(.train).frame(height: 78)
                LinearGradient(colors: [theme.band(.train), theme.band(.train).opacity(0)], startPoint: .top, endPoint: .bottom).frame(height: 50)
                Spacer(minLength: 0)
            }
        }
        .background(theme.paper)
        .onAppear { sel = w.start(request.field) }
        .onChange(of: sel) { _, _ in if touched { Haptics.play(.tick) } }
        .onDisappear { if let i = sel { request.commit(w.fieldText(i)) } }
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

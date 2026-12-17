import SwiftUI
import UIKit
import AppCore

/* The page the app opens on when its store will not open (AppModel.storeError): no tabs, nothing
   written, the file left as it is, and the details to copy. Never a crash at every launch. */
struct StoreErrorView: View {
    @Environment(AppModel.self) private var app
    @State private var copied = false
    var body: some View {
        let theme = app.theme
        ZStack {
            theme.paper.ignoresSafeArea()
            VStack(alignment: .leading, spacing: 16) {
                Text(ImportNote.storeTitle).studio(26, 300).foregroundStyle(theme.ink)
                Text(ImportNote.storeBody).studio(15, 400).foregroundStyle(theme.ink.opacity(0.8))
                    .fixedSize(horizontal: false, vertical: true)
                PillButton(title: copied ? "Copied" : "Copy details", theme: theme, height: 48, padding: 24, size: 11.5, tracking: 2.3) {
                    UIPasteboard.general.string = "Pacemade \(app.version)\nStore would not open: \(app.storeError ?? "")"
                    copied = true
                }
            }
            .padding(.horizontal, 22)
        }
    }
}

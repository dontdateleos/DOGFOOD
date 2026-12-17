import SwiftUI
import AppCore

/* Track › History's pages in the old app's detail-page look (#s2page): Track's colour fading in
   from the top, an outlined back button, a 46 pt title, a small line under it, hairline rows.
   All workouts (See all ›) by month, newest first; PRs (PRs set ›) in History's twelve weeks.
   A workout's own page and a lift's page are not built yet, so the rows do not open anything. */
struct TrackListPage: View {
    @Environment(AppModel.self) private var app
    let page: String
    let topInset: CGFloat

    var body: some View {
        let theme = app.theme
        let h = TrackHistory(day: app.day, records: app.records, content: app.content)
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                header(page == "prs" ? "PRs" : "All workouts",
                       page == "prs" ? "\(h.prRows.count) in 12 weeks" : "\(h.all.count) logged", theme)
                if page == "prs" {
                    VStack(spacing: 0) {
                        ForEach(Array(h.prRows.enumerated()), id: \.offset) { _, r in row(r.title, r.sub, theme) }
                    }
                    .padding(.horizontal, gutter).rise(0)
                } else if h.all.isEmpty {
                    Text("Nothing logged yet.").studio(14, 400).foregroundStyle(theme.ink).padding(.horizontal, gutter)
                } else {
                    ForEach(Array(h.months(today: app.day.today).enumerated()), id: \.offset) { i, g in
                        VStack(spacing: 0) {
                            HStack {
                                Text(g.label.uppercased()).studio(11, 500, tracking: 0.99)
                                Spacer()
                                Text("\(g.list.count)").studio(11, 500).opacity(0.6)
                            }
                            .foregroundStyle(theme.ink).padding(.bottom, 8)
                            ForEach(Array(g.list.enumerated()), id: \.offset) { _, w in row(w.name, w.sub, theme) }
                        }
                        .padding(.horizontal, gutter).padding(.top, i == 0 ? 0 : 14)
                        .rise(min(i, 4))
                    }
                }
                Spacer(minLength: 60)
            }
            .padding(.top, topInset)
        }
        .scrollIndicators(.hidden)
        .ignoresSafeArea(edges: .top)
        .background(alignment: .top) {
            let band = theme.band(.track), top = theme.mode == .white ? 0.62 : 1.0
            LinearGradient(colors: [band.opacity(top), band.opacity(0)], startPoint: .top, endPoint: .bottom)
                .frame(height: 280 + topInset)
                .ignoresSafeArea(edges: .top)
        }
        .background(theme.paper.ignoresSafeArea())
    }

    private func header(_ title: String, _ sub: String, _ theme: Theme) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            ZStack(alignment: .topLeading) {
                Button { app.trackPage = nil } label: {
                    Circle().strokeBorder(theme.ink.opacity(0.34), lineWidth: 1).frame(width: 46, height: 46)
                        .overlay(BackChevron().stroke(theme.ink, style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round)).frame(width: 20, height: 20))
                        .contentShape(Circle())
                }
                .buttonStyle(.studio).offset(x: 14, y: 12)
                .accessibilityLabel("Back")
                Text(title).studio(title.count > 12 ? 40 : 46, 500, tracking: -2.3).foregroundStyle(theme.ink)
                    .frame(height: 45).offset(x: 20, y: 78)
            }
            .frame(width: 390, height: 150, alignment: .topLeading)
            Text(sub.uppercased()).studio(11, 500, tracking: 0.99).foregroundStyle(theme.ink)
                .padding(.top, 4).padding(.horizontal, gutter).padding(.bottom, 14)
        }
    }

    private func row(_ title: String, _ sub: String, _ theme: Theme) -> some View {
        VStack(alignment: .leading, spacing: 2.5) {
            Text(title).studio(15, 500).lineLimit(1)
            Text(sub).studio(13, 500)
        }
        .foregroundStyle(theme.ink)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 12)
        .overlay(alignment: .bottom) { Rectangle().fill(theme.ink.opacity(0.34)).frame(height: 1) }
    }
}

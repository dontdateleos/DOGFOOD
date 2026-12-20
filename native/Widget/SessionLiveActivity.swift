import WidgetKit
import SwiftUI
import ActivityKit

/*
 THE SESSION, ON THE LOCK SCREEN AND IN THE DYNAMIC ISLAND, while you lift.

 The lift in hand, the set you just logged and the rest countdown, so the next set can start
 without unlocking the phone. The countdown runs on the lock screen's own clock from an end
 time (see SessionActivityAttributes); once it is up the line says so instead of sitting at 0:00.
*/
private let ground = Color(red: 0.067, green: 0.067, blue: 0.067)
private let lime = Color(red: 0.949, green: 0.937, blue: 0.91)   // cream ink; the name stays so the island code below is untouched
private let dimInk = Color(red: 0.54, green: 0.54, blue: 0.54)

private struct RestClock: View {
    let ends: Date?
    var body: some View {
        if let end = ends, end > Date() {
            Text(timerInterval: Date()...end, countsDown: true)
                .monospacedDigit()
        } else {
            Text("Go")
        }
    }
}

/// dogfood://session: the app opens today's session (NativeBridge.open).
private let sessionURL = URL(string: "dogfood://session")

private func restLabel(_ ends: Date?) -> String {
    if let end = ends, end > Date() { return "REST" }
    return "NEXT SET"
}

struct SessionLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: SessionActivityAttributes.self) { context in
            ZStack(alignment: .topTrailing) {
                ContourCorner(ink: lime).frame(width: 150, height: 110)
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text(context.attributes.title.uppercased())
                            .font(.system(size: 10, weight: .medium)).kerning(1.6).foregroundColor(dimInk)
                        Spacer()
                        if let c = context.state.charge {
                            Text("CHARGE \(c)").font(.system(size: 10, weight: .medium)).kerning(1.6).foregroundColor(dimInk)
                                .accessibilityLabel("Charge \(c)")
                        }
                    }
                    HStack(alignment: .firstTextBaseline) {
                        RestClock(ends: context.state.restEnds)
                            .font(.system(size: 38, weight: .light))
                            .foregroundColor(lime)
                        // "REST" beside a running countdown; once it is up, "NEXT SET" beside Go.
                        Text(restLabel(context.state.restEnds)).font(.system(size: 10, weight: .medium)).kerning(1.6).foregroundColor(dimInk)
                        Spacer(minLength: 0)
                    }
                    Rectangle().fill(lime.opacity(0.3)).frame(height: 0.5)
                    Text(context.state.exercise).font(.system(size: 15, weight: .regular)).foregroundColor(lime).lineLimit(1)
                    HStack {
                        Text(context.state.detail).font(.system(size: 12)).foregroundColor(dimInk).lineLimit(1)
                        if let next = context.state.next {
                            Spacer(minLength: 8)
                            Text(next).font(.system(size: 12, weight: .medium)).foregroundColor(lime).lineLimit(1)
                        }
                    }
                }
            }
            .padding(16)
            .activityBackgroundTint(ground)
            .activitySystemActionForegroundColor(.white)
            // A tap opens the session in the app.
            .widgetURL(sessionURL)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(context.state.exercise).font(.headline).lineLimit(1)
                        Text(context.state.detail).font(.caption).foregroundColor(.secondary).lineLimit(1)
                    }
                }
                DynamicIslandExpandedRegion(.trailing) {
                    RestClock(ends: context.state.restEnds)
                        .font(.system(size: 26, weight: .bold, design: .rounded))
                        .foregroundColor(lime)
                        .frame(minWidth: 64, alignment: .trailing)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    HStack {
                        Text(context.state.next ?? context.attributes.title).font(.caption).foregroundColor(.secondary)
                        Spacer()
                        if let c = context.state.charge { Text("Charge \(c)").font(.caption).foregroundColor(.secondary) }
                    }
                }
            } compactLeading: {
                Image(systemName: "dumbbell.fill").foregroundColor(lime)
            } compactTrailing: {
                RestClock(ends: context.state.restEnds)
                    .font(.system(size: 14, weight: .semibold, design: .rounded))
                    .foregroundColor(lime)
                    .frame(maxWidth: 48)
            } minimal: {
                Image(systemName: "dumbbell.fill").foregroundColor(lime)
            }
            .keylineTint(lime)
            .widgetURL(sessionURL)
        }
    }
}

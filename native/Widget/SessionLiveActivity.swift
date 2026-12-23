import WidgetKit
import SwiftUI
import ActivityKit
import AppIntents

/*
 THE SESSION, ON THE LOCK SCREEN AND IN THE DYNAMIC ISLAND, while you lift.

 The lift in hand, the set you just logged and the rest countdown, so the next set can start
 without unlocking the phone. The countdown runs on the lock screen's own clock from an end
 time (see SessionActivityAttributes); once it is up the line says so instead of sitting at 0:00.

 With a set still to do it shows that set and logs it from here (LockRest below): the rest counting
 down over a thin line, "Set 3 of 4", the lift, "Next: 85 kg × 5", and two buttons, Log and +30 s
 (Shared/SessionIntents.swift; the app does the logging). After the last set it says so and a tap
 opens the app to finish. A state without those words (an older build's) draws as before.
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

/// The mark's volt, for the rest line and the Log button.
private let volt = Color(red: 0.847, green: 0.98, blue: 0.212)

private func resting(_ s: SessionActivityAttributes.ContentState) -> Bool {
    if let end = s.restEnds, end > Date() { return true }
    return false
}

/// The thin line that runs down with the rest; a hairline when none is running.
private struct RestLine: View {
    let state: SessionActivityAttributes.ContentState
    var body: some View {
        if let start = state.restStarted, let end = state.restEnds, start < end, end > Date() {
            ProgressView(timerInterval: start...end, countsDown: true) { EmptyView() } currentValueLabel: { EmptyView() }
                .progressViewStyle(.linear)
                .tint(volt)
                .frame(height: 3)
                .accessibilityHidden(true)
        } else {
            Rectangle().fill(lime.opacity(0.3)).frame(height: 1).frame(height: 3)
        }
    }
}

/// Log the next set, and +30 s while a rest runs. Each is 44 pt high.
private struct LockButtons: View {
    let state: SessionActivityAttributes.ContentState
    var body: some View {
        HStack(spacing: 8) {
            if let title = state.logTitle, let lift = state.upLift, let set = state.logSet, let day = state.day, let slot = state.slot {
                Button(intent: LogSetIntent(day: day, slot: slot, lift: lift, index: set)) {
                    Text(title.uppercased())
                        .font(.system(size: 12, weight: .semibold)).kerning(1.1).lineLimit(1).minimumScaleFactor(0.7)
                        .foregroundColor(.black)
                        .padding(.horizontal, 12)
                        .frame(maxWidth: .infinity).frame(height: 44)
                        .background(Capsule().fill(volt))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(state.logSpoken ?? title)
            }
            if resting(state) {
                Button(intent: AddRestIntent()) {
                    Text("+30 S")
                        .font(.system(size: 12, weight: .semibold)).kerning(1.1).lineLimit(1)
                        .foregroundColor(lime)
                        .padding(.horizontal, 18).frame(height: 44)
                        .overlay(Capsule().strokeBorder(lime.opacity(0.6), lineWidth: 1))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Add 30 seconds of rest")
            }
        }
    }
}

/// The Lock Screen with a set still to do, or after the last one.
private struct LockRest: View {
    let state: SessionActivityAttributes.ContentState
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("UPTEMPO").font(.system(size: 10, weight: .medium)).kerning(1.6).foregroundColor(dimInk)
                Spacer()
                if let set = state.setLine {
                    Text(set).font(.system(size: 12)).foregroundColor(dimInk).lineLimit(1)
                }
            }
            if let done = state.done {
                Text(done).font(.system(size: 17, weight: .regular)).foregroundColor(lime).lineLimit(2)
                    .frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 8)
                Text(state.exercise + " \u{00B7} " + state.detail).font(.system(size: 12)).foregroundColor(dimInk).lineLimit(1)
            } else {
                HStack(alignment: .center, spacing: 10) {
                    RestClock(ends: state.restEnds)
                        .font(.system(size: 34, weight: .light))
                        .foregroundColor(lime)
                        .lineLimit(1).minimumScaleFactor(0.6)
                        .frame(width: 104, alignment: .leading)
                    Spacer(minLength: 0)
                    VStack(alignment: .trailing, spacing: 3) {
                        Text(state.upLift ?? state.exercise).font(.system(size: 15, weight: .regular)).foregroundColor(lime).lineLimit(1)
                        if let next = state.upNext {
                            Text(next).font(.system(size: 12)).foregroundColor(dimInk).lineLimit(1)
                        }
                    }
                }
                RestLine(state: state)
                LockButtons(state: state).padding(.top, 3)
            }
        }
    }
}

struct SessionLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: SessionActivityAttributes.self) { context in
            if context.state.logTitle != nil || context.state.done != nil {
                LockRest(state: context.state)
                    .padding(.horizontal, 16).padding(.vertical, 13)
                    .activityBackgroundTint(ground)
                    .activitySystemActionForegroundColor(.white)
                    // A tap off the buttons opens the session in the app.
                    .widgetURL(sessionURL)
            } else {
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
            }
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    VStack(alignment: .leading, spacing: 2) {
                        // With a set to do: its lift and "Set 3 of 4"; else the set just logged.
                        Text(context.state.upLift ?? context.state.exercise).font(.headline).lineLimit(1)
                        Text(context.state.setLine ?? context.state.detail).font(.caption).foregroundColor(.secondary).lineLimit(1)
                    }
                }
                DynamicIslandExpandedRegion(.trailing) {
                    RestClock(ends: context.state.restEnds)
                        .font(.system(size: 26, weight: .bold, design: .rounded))
                        .foregroundColor(lime)
                        .frame(minWidth: 64, alignment: .trailing)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    if let done = context.state.done {
                        Text(done).font(.caption).foregroundColor(.secondary).frame(maxWidth: .infinity, alignment: .leading)
                    } else if context.state.logTitle != nil {
                        VStack(alignment: .leading, spacing: 6) {
                            if let next = context.state.upNext { Text(next).font(.caption).foregroundColor(.secondary).lineLimit(1) }
                            RestLine(state: context.state)
                            LockButtons(state: context.state)
                        }
                    } else {
                    HStack {
                        Text(context.state.next ?? context.attributes.title).font(.caption).foregroundColor(.secondary)
                        Spacer()
                        if let c = context.state.charge { Text("Charge \(c)").font(.caption).foregroundColor(.secondary) }
                    }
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

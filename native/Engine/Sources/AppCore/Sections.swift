import Foundation
import Engine
import StoreCore

/* SECTIONS (Settings › Sections): Fuel and Recover can each be switched off by someone who does
   not plan to use them. Train, Plan and Progress cannot. Off is one stored word
   (settings:sectionFuel, settings:sectionRecover = "off"; absent or anything else is on), read
   here and nowhere else. Nothing is deleted. With Recover off Apple Health is not read for sleep
   or the night's figures (healthDay); switched back on, the last 60 days are read again.

   Recover off: no Charge anywhere. The morning's readiness is "not available", exactly as for
   someone with no nights yet (Readings.init), so the sessions are not changed by it, the bedtime
   note, the Low Charge note and the Sleep moment never fire, Progress drops Charge, resting heart
   rate, sleep and sleep debt, and the widget shows today's session.
   Fuel off: no Fuel moment, and Charge reads nothing from food or water (Pillars.drains). */
public enum Sections {
    public static let fuelKey = "settings:sectionFuel", recoverKey = "settings:sectionRecover"

    public static func fuelOn(_ r: RecordBag) -> Bool { r.string(fuelKey) != "off" }
    public static func recoverOn(_ r: RecordBag) -> Bool { r.string(recoverKey) != "off" }

    /// The write that flips one, and the toast that says it.
    public static func setFuel(_ on: Bool) -> [RecordWrite] { [(fuelKey, .string(on ? "on" : "off"))] }
    public static func setRecover(_ on: Bool) -> [RecordWrite] { [(recoverKey, .string(on ? "on" : "off"))] }
    public static func toast(fuel on: Bool) -> String { on ? "Fuel on" : "Fuel off" }
    public static func toast(recover on: Bool) -> String { on ? "Recover on" : "Recover off" }

    // MARK: Apple Health

    /// What only Recover uses of a day read from Apple Health (the reader's field names): the night,
    /// resting heart rate, breathing, temperature and blood oxygen. Not asked for or read while it is off.
    public static let recoverHealth: Set<String> = [
        "restingHR", "sleepingHR", "hrNadirFrac", "respiratoryRate", "wristTempC", "spo2", "sleepHours", "deepMin", "remMin", "coreMin",
        "awakeMin", "bedStart", "wakeAt", "sleepSource", "sleepGaps", "sleepStages", "naps"]
    /// How far back is read when Recover is switched on again: as far as the reader goes.
    public static let recoverBackDays = 60
    /// A day as it may be kept: without those while Recover is off (it can be switched off during a read).
    public static func healthDay(_ d: JSONObject, _ r: RecordBag) -> JSONObject {
        guard !recoverOn(r) else { return d }
        var out = d
        for k in recoverHealth { out[k] = nil }
        return out
    }

    // MARK: tabs

    /// Every tab, in the bar's order (the app's Tab raw values).
    public static let allTabs = ["train", "fuel", "recover", "build", "track"]
    /// The tabs that are on: the bar, the swipe and the warm-up walk these.
    public static func tabs(_ r: RecordBag) -> [String] {
        allTabs.filter { $0 == "fuel" ? fuelOn(r) : $0 == "recover" ? recoverOn(r) : true }
    }
    /// Where a tab asked for opens: itself, or Train when it is off (a reminder's or the widget's link).
    public static func landing(_ tab: String, _ r: RecordBag) -> String { tabs(r).contains(tab) ? tab : "train" }

    // MARK: Settings

    public static let title = "Sections"
    public static let fuelNote = "Meals, water and targets. Off hides the tab and its reminders."
    public static let recoverNote = "Charge and sleep. Off hides the tab, sessions stop changing with Charge, and the app stops reading your sleep, resting heart rate and other overnight readings from Apple Health. Heart rate during workouts is still read."
    public static let keepNote = "Nothing is deleted. Turn one back on and it picks up where it left off."

    /// The row's line: what is inside, or what is off.
    public static func sub(_ r: RecordBag) -> String {
        switch (fuelOn(r), recoverOn(r)) {
        case (true, true): return "Fuel \u{00B7} Recover"
        case (false, true): return "Fuel off"
        case (true, false): return "Recover off"
        case (false, false): return "Fuel and Recover off"
        }
    }
    /// Settings' main rows: Sections after Display, and Notifications without Low Charge when Recover is off.
    public static func mainRows(_ r: RecordBag) -> [SettingsScreen.Row] {
        var out: [SettingsScreen.Row] = []
        for row in SettingsScreen.main {
            var row = row
            if row.id == "notifications", !recoverOn(r) { row.sub = "Session reminders \u{00B7} Sunday recap" }
            out.append(row)
            if row.id == "display" { out.append(SettingsScreen.Row("sections", title, sub(r))) }
        }
        return out
    }
    /// Appearance's full-screen moments switch: only the ones whose section is on; nil with neither.
    public static func momentsLabel(_ r: RecordBag) -> String? {
        switch (fuelOn(r), recoverOn(r)) {
        case (true, true): return "Sleep in the morning, Fuel at night \u{2014} full screen"
        case (false, true): return "Sleep in the morning, full screen"
        case (true, false): return "Fuel at night, full screen"
        case (false, false): return nil
        }
    }

    // MARK: what goes quiet

    /// Recover off: the readiness of someone with nothing logged (not available), so nothing downstream has a Charge.
    static func noReadiness(day: AppDay, content: EngineContent) -> Readiness.Result {
        Readiness.compute(asOf: day.today, SignalInputs(today: day.today, library: content.library))
    }
    /// Progress' measures that belong to Recover.
    static let recoverMetrics: [TrackScreen.Metric] = [.charge, .restingHR, .sleepHrs, .sleepDebt]
    /// Progress with nothing to show: without Recover there are no check-ins to wait for.
    public static func trendsWait(_ r: RecordBag) -> String {
        recoverOn(r) ? EmptyText.trends.line : "Fills in as you weigh in and log sessions."
    }
    /// Fuel off: Recover's advice keeps its words but not the button into Fuel's water sheet.
    static func help(_ h: RecoverScreen.Help?, _ r: RecordBag) -> RecoverScreen.Help? {
        guard var h, !fuelOn(r), h.link == .water else { return h }
        h.button = nil; h.link = nil
        return h
    }

    /// The widget with Recover off: today's session and where a tap goes, no Charge. "off" tells
    /// the widget to draw the session (or the mark alone) rather than an empty Charge.
    static func widget(day: AppDay, records: RecordBag, content: EngineContent) -> JSONObject {
        let t = day.today
        var session = "", link = "today"
        if let b = Today(day: day, records: records, content: content).block, let type = b.string("type") {
            let done = Readings.sessions(records).contains { $0.date == t && $0.type == type }
            session = done ? "Done for today" : PlannedWeek.title(b)
            if !done, type == "strength" || type == "run" { link = "session" }
        }
        return JSONObject([("day", .string(t)), ("off", .bool(true)), ("session", .string(session)), ("link", .string(link))])
    }
}

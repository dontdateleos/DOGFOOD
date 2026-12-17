import Foundation
import Engine
import StoreCore

/* Settings (the gear) in its Studio look: five rows, each a page of rows, each row a page with
   its controls (MENUS.settings, __stSet). The cut items are left out: Banner, calm mode, own text
   size and high contrast (CUTS 1, 17), the paste-in and copy boxes (15), the changelog (19), the
   Subscriptions clause (18). Each line says what it is set to, from the records
   (renderSettingsSummaries). */
public struct SettingsScreen {
    public struct Row: Equatable, Identifiable {
        public var id: String
        public var title: String, sub: String?
        public init(_ id: String, _ title: String, _ sub: String?) { self.id = id; self.title = title; self.sub = sub }
    }

    public static let main: [Row] = [
        Row("devices", "Devices & recovery", "Apple Health \u{00B7} how hard to push \u{00B7} body"),
        Row("display", "Display", "Theme \u{00B7} text size \u{00B7} units"),
        Row("notifications", "Notifications", "Reminders \u{00B7} smart rest"),
        Row("backup", "Backup & data", "Back up \u{00B7} restore \u{00B7} report a problem"),
        Row("about", "About", "Version \u{00B7} the score \u{00B7} terms"),
    ]
    public static func title(_ page: String) -> String { main.first { $0.id == page }?.title ?? page }

    public static let goalProfiles: [(key: String, label: String)] = [("perform", "Perform"), ("balanced", "Balanced"), ("longevity", "Longevity")]

    let records: RecordBag
    public init(records: RecordBag) { self.records = records }
    /// What About says beside the score readouts (ScoreReadouts.summary and Weights.summary).
    public var scoreLogSummary = "steady"
    public var weightsSummary = "starting weights"

    public var goalProfile: String { records.string("settings:goalProfile") ?? "balanced" }
    public var healthConnected: Bool { records.string("settings:nativeHealth") == "on" }
    public var theme: String { records.string("studio:mode") == "black" ? "black" : "white" }
    public var units: (w: String, d: String) {
        let u = records.object("settings:units")
        return (u?.string("w") == "lb" ? "lb" : "kg", u?.string("d") == "mi" ? "mi" : "km")
    }
    public var contours: String { records.string("studio:contours") ?? "on" }
    public var tabColour: Bool { records.string("studio:tabcolour") == "on" }
    public var haptics: Bool { records.string("settings:haptics") != "off" }
    public var workoutReminders: Bool { records["settings:workoutReminders"]?.lenientBool ?? (records.string("settings:workoutReminders") == "on") }
    /// On unless set off (smartRestOn: the web reads anything but `off` as on).
    public var smartRest: Bool { records.string("settings:smartRest") != "off" }

    /// The rows of each page and what they say.
    public func rows(_ page: String) -> [Row] {
        switch page {
        case "devices":
            return [Row("health", "Connect devices", healthConnected ? "Apple Health connected" : "none connected"),
                    Row("push", "How hard to push", Self.goalProfiles.first { $0.key == goalProfile }?.label ?? "Balanced"),
                    Row("bodymetrics", "Body metrics", "Height \u{00B7} year born \u{00B7} body fat")]
        case "display":
            return [Row("appearance", "Appearance", theme),
                    Row("units", "Units", "\(units.w) \u{00B7} \(units.d)")]
        case "about":
            return [Row("version", "Version", nil),
                    Row("scorelog", "Why the score moved", scoreLogSummary),
                    Row("weights", "What the score is made of", weightsSummary),
                    Row("datagoes", "Where your data goes", "Stays on this phone"),
                    Row("legal", "Legal", "Terms \u{00B7} privacy")]
        default: return []
        }
    }

    /// "28 mornings · 24 sessions · 2 injuries" beside Start fresh (countStoredRecords).
    public var counts: String {
        let e = records.keys(prefix: "entry:").filter { $0.count > 6 }.count
        let s = records.keys(prefix: "training:").count, i = records.keys(prefix: "injury:").count
        let said = [e > 0 ? "\(e) morning\(e == 1 ? "" : "s")" : nil, s > 0 ? "\(s) session\(s == 1 ? "" : "s")" : nil,
                    i > 0 ? "\(i) injur\(i == 1 ? "y" : "ies")" : nil].compactMap { $0 }
        return said.isEmpty ? "nothing stored yet" : said.joined(separator: " \u{00B7} ")
    }

    /// "last export today" (daysAgoWord), from when this phone last exported.
    public static func lastExport(_ atMs: Double?, nowMs: Double) -> String {
        guard let at = atMs else { return "never exported" }
        let d = Int(((nowMs - at) / 86_400_000).rounded(.down))
        return "last export " + (d <= 0 ? "today" : d == 1 ? "yesterday" : "\(d) days ago")
    }

    /// Copy diagnostics: the version and a summary, nothing personal.
    public func diagnostics(version: String, day: AppDay) -> String {
        var fam: [String: Int] = [:]
        for k in records.keys { fam[String(k.split(separator: ":").first ?? ""), default: 0] += 1 }
        return (["Pacemade \u{03B2} \(version)", "Day \(day.today) (\(day.timeZone.identifier))", "Records \(records.keys.count)"]
                + fam.keys.sorted().map { "\($0): \(fam[$0]!)" }).joined(separator: "\n")
    }

    // MARK: words

    public static let dataGoes = [
        "Everything you log stays on this device. You don\u{2019}t need an account, and nothing is copied online unless you turn on personal sync. Nobody else can see it.",
        "Two things do leave the device, and only if you set them up:",
        "Apple Health. Pacemade reads Apple Health on your phone and saves the workouts you log here back to it. Nothing is sent anywhere else.",
        "Personal sync. Off until you turn it on. It stores a copy of your plans and summary in your own cloud account, or in a folder you choose.",
        "No analytics, no ads, nothing sold. Clearing the app\u{2019}s data deletes everything for good, so export a backup now and then.",
    ]
    public static let legalNote = "Pacemade is not medical advice. Check with a doctor before you train hard."
    /// Legal › Terms and Privacy policy, word for word from the old app (each opens as its own fold).
    public static let legalEffective = "Effective 10 December 2026"
    public static let terms: [(String, String)] = [
        ("1. Licence", "Pacemade is licensed to you under Apple\u{2019}s standard licence agreement for apps, which you accept when you download it: apple.com/legal/internet-services/itunes/dev/stdeula."),
        ("2. Not medical advice", "Pacemade gives general training and recovery information. It is not medical advice, and it does not replace a doctor, physiotherapist or other qualified professional. Check with a doctor before you start or push hard, especially if you have an injury, a health condition, or are pregnant. Stop and get advice if you feel chest pain, dizziness or unusual pain. Scores such as Charge are estimates, not diagnoses."),
        ("3. Training is your call", "You choose what to do and how hard. Pacemade\u{2019}s suggestions, including those that work around an injury, are general and may not suit you. You train at your own risk."),
        ("4. Subscriptions", "If you subscribe, Apple bills you and renews the subscription automatically unless you cancel at least 24 hours before the period ends. You can manage or cancel it in iOS Settings under your Apple ID, then Subscriptions."),
        ("5. Your rights", "The app is provided as it is. Nothing in these terms limits any right you have under the Australian Consumer Law or other law that cannot be excluded."),
        ("Contact", "Questions, or a request to delete data we hold: open an issue at github.com/dontdateleos/dogfood/issues (public, so please leave out personal details). Your data lives only on your phone, so there is nothing on our side to delete."),
    ]
    public static let privacy: [(String, String)] = [
        ("1. Who this is from", "Pacemade is made by an independent developer in Australia. In this policy, \u{201C}we\u{201D} means that developer. Contact details are at the bottom."),
        ("2. What the app handles", "What you type in: morning check-ins, workouts and sets, runs, meals and water, body measurements, goals, injuries and notes.\nWhat it reads from Apple Health, if you allow it: sleep, heart rate, resting heart rate, respiratory rate, sleeping wrist temperature, body weight, body fat, VO2 max, steps, active energy and workouts. This includes data that devices such as Oura write into Apple Health.\nWhat it saves to Apple Health: the workouts you log in Pacemade (type, start and end time, estimated active calories, and distance for runs), so they count toward your Activity rings. You can turn this off in Settings, under Apple Health."),
        ("3. Where it is kept", "On your iPhone, in the app\u{2019}s own storage. A small summary (today\u{2019}s Charge) is shared with the Pacemade widget on your lock screen and home screen through an app group on the same phone. You do not need an account, and none of this is sent to us."),
        ("4. What it is used for", "To work out how recovered you are, plan and adjust your training, and show your history back to you. Nothing else."),
        ("5. What we never do", "No ads. No analytics or tracking. No selling or sharing your data. Health data is never used for advertising or passed to anyone."),
        ("6. Things that can leave your phone, only if you turn them on", "Backups. When you export your data, the file goes where you choose in the iOS share sheet.\nHealth Shortcut. Off by default. If you set up a Shortcut to send numbers to your own server, they go where you point it.\nPersonal sync. An advanced setting that is off by default. If you turn it on and create an account, your email address and the plan and summary data the app exports are stored with our cloud provider, Supabase, so that a coach tool you control can read them. You can sign out at any time."),
        ("7. Notifications", "Reminders are scheduled on your phone. They are off until you ask for one. Nothing is pushed from a server."),
        ("8. Your choices", "Export all your data, or erase it, from Settings. Erasing is permanent. You can switch off Pacemade\u{2019}s Apple Health access at any time in iOS Settings under Health, Data Access & Devices. You can turn off notifications in iOS Settings."),
        ("9. Children", "Pacemade is not aimed at children under 16."),
        ("10. Privacy law", "We handle personal information in line with the Australian Privacy Principles, and apply the same care to everyone wherever they live."),
        ("11. Changes", "If this policy changes in a way that matters, the app will say so before the change takes effect. The date at the top is the date of the latest version."),
        ("Contact", "Questions, or a request to delete data we hold: open an issue at github.com/dontdateleos/dogfood/issues (public, so please leave out personal details). Your data lives only on your phone, so there is nothing on our side to delete."),
    ]
}

/* Settings › Body metrics (the old app's Body metrics group): height and body fat on a dated
   record (bodymetrics:<today>, keeping the latest weight), year born and the strength standard as
   settings, saved the moment they change. */
public enum BodyMetrics {
    /// getLatestBodyMetrics: the record with the latest date on or before a day.
    public static func latest(_ r: RecordBag, asOf d: String) -> JSONObject? {
        guard let k = r.keys(prefix: "bodymetrics:").filter({ String($0.dropFirst(12)) <= d }).last, var o = r.object(k) else { return nil }
        if o["date"] == nil { o["date"] = .string(String(k.dropFirst(12))) }
        return o
    }
    /// "Updated 14 Jun. Weight is logged in Build › Weight."
    public static func note(_ r: RecordBag, today: String) -> String {
        let tail = "Weight is logged in Build \u{203A} Weight."
        guard let d = latest(r, asOf: today)?.string("date") else { return tail }
        let p = d.split(separator: "-").compactMap { Int($0) }
        let m = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
        return "Updated \(p[2]) \(m[p[1] - 1]). " + tail
    }
    /// Save: today's record with the height and body fat typed and the latest weight. nil when
    /// neither is a number ("Enter your height").
    public static func save(height: String, bodyFat: String, records r: RecordBag, today: String) -> RecordWrite? {
        let h = Double(height.trimmingCharacters(in: .whitespaces)), bf = Double(bodyFat.trimmingCharacters(in: .whitespaces))
        guard h != nil || bf != nil else { return nil }
        let w = latest(r, asOf: today)?.number("weight")
        return ("bodymetrics:\(today)", .object(JSONObject([("date", .string(today)), ("height", h.map { .number($0) } ?? .null),
                                                           ("weight", w.map { .number($0) } ?? .null), ("bodyFat", bf.map { .number($0) } ?? .null)])))
    }
}

import Foundation
import Engine
import StoreCore

/* Settings (the gear): five rows that say what is inside (owner, 1 January 2027), each a page of plain
   rows. The page ids are older than the names (links and the pictures use them): bodymetrics is You,
   devices is Phone and watch, display is Look, backup is Your data, about is Account. Each line on a
   page says what it is set to, from the records. */
public struct SettingsScreen {
    public struct Row: Equatable, Identifiable {
        public var id: String
        public var title: String, sub: String?
        public init(_ id: String, _ title: String, _ sub: String?) { self.id = id; self.title = title; self.sub = sub }
    }

    public static let main: [Row] = [
        Row("bodymetrics", "You", "Male or female, height, year born, units"),
        Row("devices", "Phone and watch", "Apple Health, notifications, coach"),
        Row("display", "Look", "Theme, text size, tabs shown"),
        Row("backup", "Your data", "Back up, restore, bring your history"),
        Row("about", "Account", "Subscription, sign in, about"),
    ]
    public static func title(_ page: String) -> String { main.first { $0.id == page }?.title ?? page }

    public static let goalProfiles: [(key: String, label: String)] = [("perform", "Perform"), ("balanced", "Balanced"), ("longevity", "Longevity")]
    /// What the three change: how low Charge goes before a day is eased (TrainMore.goalThresholds).
    public static let pushLine = "Perform keeps you training on a lower Charge. Longevity eases off sooner. Balanced sits between."

    let records: RecordBag
    public init(records: RecordBag) { self.records = records }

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
    /// The Sleep and Fuel moment screens, on unless switched off.
    public var moments: Bool { Moment.isOn(records) }
    public var workoutReminders: Bool { ReminderTimes.workoutOn(records) }
    /// On unless switched off (LowChargeMorning).
    public var lowChargeMornings: Bool { LowChargeMorning.isOn(records) }
    /// On unless set off (smartRestOn: the web reads anything but `off` as on). Switched in the
    /// log sheet's rest timer, where it acts.
    public var smartRest: Bool { records.string("settings:smartRest") != "off" }

    /// The rows of each page and what they say.
    public func rows(_ page: String) -> [Row] {
        switch page {
        case "devices":
            return [Row("health", "Apple Health", healthConnected ? "Connected" : "Not connected"),
                    Row("notifications", "Notifications", Sections.recoverOn(records) ? "Session reminders, low Charge, bedtime" : "Session reminders, Sunday recap"),
                    Row("coach", "Coach", CoachKey.mainSub),
                    Row("cycle", "Your normal", CycleNormal.rowSub(records))]
        case "display":
            return [Row("sections", Sections.title, Sections.sub(records))]
        case "about":
            return [Row("datagoes", "Where your data goes", "This phone \u{00B7} optional backup"),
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
        let d = Whole.int(((nowMs - at) / 86_400_000).rounded(.down))
        return "last export " + (d <= 0 ? "today" : d == 1 ? "yesterday" : "\(d) days ago")
    }

    /// Copy diagnostics: the version and a summary, nothing personal.
    public func diagnostics(version: String, day: AppDay) -> String {
        var fam: [String: Int] = [:]
        for k in records.keys { fam[String(k.split(separator: ":").first ?? ""), default: 0] += 1 }
        return (["Uptempo \u{03B2} \(version)", "Day \(day.today) (\(day.timeZone.identifier))", "Records \(records.keys.count)"]
                + fam.keys.sorted().map { "\($0): \(fam[$0]!)" }).joined(separator: "\n")
    }

    // MARK: words

    /// Look: there is no text size of the app's own.
    public static let textSize = "Follows your iPhone. Change it in the iPhone\u{2019}s Settings \u{203A} Accessibility \u{203A} Display & Text Size."
    /// Report a problem: what is copied and where to send it.
    public static let report = "This copies the app\u{2019}s version, the date, your time zone and how many records it holds, not what is in them. Nothing is sent. Paste it in an email to \(supportEmail) and say what went wrong."
    /// The account's row: "Sign in" until you have.
    public static func accountRow(email: String?, dropped: Bool) -> Row {
        if let email { return Row("account", "Account & backup", "Signed in as " + email) }
        return Row("account", "Sign in", dropped ? "Signed out \u{00B7} sign in to keep backing up" : "Optional \u{00B7} keeps an encrypted backup")
    }

    public static let dataGoes = [
        "Everything you log stays on this device. You don\u{2019}t need an account, and nothing is copied online unless you sign in to an account. Nobody else can see it.",
        "These can leave the device, and only if you set them up:",
        "Apple Health. Uptempo reads Apple Health on your phone and saves the workouts you log here back to it. Nothing is sent anywhere else.",
        "Account & backup. Off until you sign in. It keeps an encrypted copy of your data in your account, so a new phone can restore it. Only your password unlocks it.",
        "Coach key. Off until you make a key in Settings \u{203A} Phone and watch \u{203A} Coach. A coach holding it can send you plans, which wait for you to accept them. With a read key, a summary of the last 90 days (sessions, Charge, sleep, weight, meals, targets, injuries) is sent to your account without encryption, so the coach can read it. Revoking the last read key deletes it from the server.",
        "No analytics, no ads, nothing sold. Clearing the app\u{2019}s data deletes everything for good, so export a backup now and then.",
    ]
    public static let legalNote = "Uptempo is not medical advice. Check with a doctor before you train hard."
    /// Legal › Terms and Privacy policy, word for word from the old app (each opens as its own fold).
    public static let legalEffective = "Effective 1 January 2027"
    /// The support and privacy contact. OWNER: replace the placeholder with the real address before
    /// release (also in docs/privacy.html and App Store Connect).
    public static let supportEmail = "support@thinkswim.com.au"
    public static let terms: [(String, String)] = [
        ("1. Licence", "Uptempo is licensed to you under Apple\u{2019}s standard licence agreement for apps, which you accept when you download it: apple.com/legal/internet-services/itunes/dev/stdeula."),
        ("2. Not medical advice", "Uptempo gives general training and recovery information. It is not medical advice, and it does not replace a doctor, physiotherapist or other qualified professional. Check with a doctor before you start or push hard, especially if you have an injury, a health condition, or are pregnant. Stop and get advice if you feel chest pain, dizziness or unusual pain. Scores such as Charge are estimates, not diagnoses."),
        ("3. Training is your call", "You choose what to do and how hard. Uptempo\u{2019}s suggestions, including those that work around an injury, are general and may not suit you. You train at your own risk."),
        ("4. Subscription", "Uptempo is paid by subscription, with a free trial: A$10.00 a month with a 7-day free trial, or A$80.00 a year with a 14-day free trial (or the price the App Store shows in your country). Apple bills your Apple ID and renews the subscription automatically unless you cancel at least 24 hours before the period ends. Manage or cancel it in iOS Settings \u{203A} your name \u{203A} Subscriptions. Without an active subscription or trial the app\u{2019}s training features stop, but you can still export your data and delete your account."),
        ("5. Your rights", "The app is provided as it is. Nothing in these terms limits any right you have under the Australian Consumer Law or other law that cannot be excluded."),
        ("Contact", "Email \(supportEmail) with a question or a privacy request (what we hold about you, a correction, or deletion). You can delete your account and everything stored with it yourself in Settings \u{203A} Your data \u{203A} Account & backup. Without an account your data lives only on your phone, and there is nothing on our side to delete."),
    ]
    public static let privacy: [(String, String)] = [
        ("1. Who this is from", "Uptempo is made by Thinkswim, an independent app studio in Australia. In this policy, \u{201C}we\u{201D} means Thinkswim. Contact details are at the bottom."),
        ("2. What the app handles", "What you type in: morning check-ins, workouts and sets, runs, meals and water, body measurements, goals, injuries and notes.\nWhat it reads from Apple Health, if you allow it: sleep, heart rate, resting heart rate, respiratory rate, sleeping wrist temperature, blood oxygen, body weight, body fat, VO2 max, steps, active energy, workouts, and the calories, protein, carbs, fat and water logged in Apple Health by you or a food app. Only if you turn on Follow my cycle: the days of your period, from which the app keeps just the first day of each. This includes data that watches, rings and other apps write into Apple Health.\nWhat it saves to Apple Health: the workouts you log in Uptempo (type, start and end time, estimated active calories, and distance for runs), so they count toward your Activity rings. You can turn this off in Settings \u{203A} Phone and watch \u{203A} Apple Health."),
        ("3. Where it is kept", "On your iPhone, in the app\u{2019}s own storage. Today\u{2019}s Charge, your next session, your last session\u{2019}s score and tonight\u{2019}s bedtime are shared with the Uptempo widget through an app group on the same phone. If you send a planned run to your Apple Watch, its name, day and steps go to Apple\u{2019}s Workout app on your own devices. You do not need an account. Nothing leaves your phone for our cloud unless you turn on Account & backup, make a coach key, or choose to send food or exercise names (section 6). Backups and coach summaries go to our cloud provider, Supabase, over an encrypted connection: the backup encrypted on your phone first, the coach summary not. Food and exercise names go to Supabase over an encrypted connection too, without your account.\nScanning a food barcode. When you scan a packet in Log a meal, the barcode\u{2019}s number is sent to Open Food Facts, a public food database, to find the product. Nothing about you or your log goes with it. Like any website, they see your internet address. The camera is used only while you scan, and no picture is taken or kept."),
        ("4. What it is used for", "To work out how recovered you are, plan and adjust your training, and show your history back to you. Nothing else."),
        ("5. What we never do", "No ads. No analytics or tracking. We never sell your data. Health data is never used for advertising or marketing, and never shared with anyone, except the training summary you choose to make readable with a coach key (section 6)."),
        ("6. Things that can leave your phone, only if you turn them on", "Export. Settings \u{203A} Your data \u{203A} Export all data makes a file of all your data, not encrypted, and the iOS share sheet sends it where you choose.\nAccount & backup. Off by default. If you create an account, your email address and a copy of your data, including what the app read from Apple Health, are stored with Supabase so you can restore them on a new phone. Each record is encrypted on your phone before it is sent, with a key made on your phone from your password. That key is never sent, so the stored backup cannot be read by us or by Supabase without your password. Your password itself goes to Supabase when you sign in, as with any email-and-password account, and Supabase keeps only a one-way hash of it. Not encrypted: your email address, the names and dates of the records (for example, which days have entries) and when they changed. If you forget your password you can set a new one from the email link, but the old backup cannot be opened with it, so you start a new backup from your phone. Like any online service, Supabase sees your internet address when the app connects.\nCoach key. Off by default. With Account & backup on, you can make a key in Settings \u{203A} Phone and watch \u{203A} Coach and give it to a coach or coaching tool you choose. Anyone holding the key can send you training plans and suggested changes, which are stored with Supabase and applied only if you accept them. If the key can read your data, the app also sends a summary of the last 90 days to your account: planned and completed sessions (lifts with their sets and weights, runs, stretching, their times, names and your notes on them), sets for each muscle, how the last four weeks went against the plan, the morning Charge score, sleep, bodyweight, meals, calories and water, your targets and goals, how your training is set up (days, sports, block), and injuries with their type, how bad they are and whether they have healed. Some parts cover less than 90 days. This summary is not encrypted, so that the holder of the key can read it, and Supabase stores it as it is sent. Revoke the key in Settings \u{203A} Phone and watch \u{203A} Coach: once no key that can read is left, the app deletes the summary from Supabase and sends no more. The five newest plans are kept. Suggestions you answered are deleted after 90 days, and ones you did not answer after 30, when the coach next sends something. Deleting your account deletes them all. For each key we store its label, when it was made and last used, and a scrambled copy that cannot be turned back into the key.\nFood names. Off by default. With Settings \u{203A} Your data \u{203A} Help grow the food list on, when you log a meal by typing it in and the app\u{2019}s food list does not have it, the app sends the name of that food, and nothing else, to Supabase so we can add it to the list. No account, amount, day or time is sent with it, and names that read as a meal or a person\u{2019}s own dish are not sent. We keep the name, how many times it has been asked for, and when it was first and last asked for. Supabase sees your internet address, as any website does; we do not keep it with the name.\nExercise names. Off by default. With Settings \u{203A} Your data \u{203A} Help grow the exercise list on, when you add a lift by typing a name the app does not have, the app sends that name, and nothing else, to Supabase so we can add it to the list. No account, sets, weights, day or time is sent with it. We keep the name, how many times it has been asked for, and when it was first and last asked for. Supabase sees your internet address, as any website does; we do not keep it with the name."),
        ("7. Subscription", "Uptempo is paid by subscription, with a free trial. Apple takes the payment and handles your billing details; we never see your card, your name or your Apple ID. The app asks Apple, on your phone, whether your subscription or trial is active, and sends nothing about it to us."),
        ("8. Deleting your account", "Settings \u{203A} Your data \u{203A} Account & backup \u{203A} Delete account deletes your account and everything stored with it on Supabase: the backup, the coach summary, plans, suggestions and keys. The data on your phone is not touched; erase it with Start fresh in Settings \u{203A} Your data."),
        ("9. Notifications", "Session reminders, the weekly recap, the bedtime note and the Low Charge morning note are made on your phone from data on your phone. Turn them off in Settings \u{203A} Phone and watch \u{203A} Notifications or in iOS Settings. Nothing is pushed from a server."),
        ("10. Your choices", "Export all your data, or erase it with Start fresh, in Settings \u{203A} Your data. Erasing is permanent. You can switch off Uptempo\u{2019}s Apple Health access at any time in the Health app (your profile \u{203A} Apps \u{203A} Uptempo) or in iOS Settings under Health, Data Access & Devices."),
        ("11. Children", "Uptempo is not aimed at children under 16."),
        ("12. Privacy law", "We handle personal information in line with the Australian Privacy Principles, and apply the same care to everyone wherever they live. You can ask what we hold about you, and ask us to correct or delete it, using the contact below. If you use Account & backup or a coach key, your email address and data are held by Supabase, Inc., which may store them outside Australia."),
        ("13. Changes", "If this policy changes in a way that matters, we will change the date at the top and say so in the app\u{2019}s release notes. The date at the top is the date of the latest version."),
        ("Contact", "Email \(supportEmail) with a question or a privacy request (what we hold about you, a correction, or deletion). You can delete your account and everything stored with it yourself in Settings \u{203A} Your data \u{203A} Account & backup. Without an account your data lives only on your phone, and there is nothing on our side to delete."),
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
    /// "Updated 14 Jun. Weight is logged in Plan › Weight."
    public static func note(_ r: RecordBag, today: String) -> String {
        let tail = "Weight is logged in Plan \u{203A} Weight."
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
        // Only a weight weighed today: last month's under today's date would be a weigh-in that never was.
        let own = r.object("bodymetrics:\(today)")
        var o = JSONObject([("date", .string(today)), ("height", h.map { .number($0) } ?? .null),
                            ("weight", own?.number("weight").map { .number($0) } ?? .null), ("bodyFat", bf.map { .number($0) } ?? .null)])
        if let s = own?["source"] { o["source"] = s }
        if own?.bool(WeightPage.removedFlag) == true { o[WeightPage.removedFlag] = .bool(true) }
        return ("bodymetrics:\(today)", .object(o))
    }
}

/// Settings › Devices: the device's name, whether it is connected and when it was last read, and
/// what the app reads from it.
public enum DevicesPage {
    public static let name = "Apple Health"
    /// "Connected · last read Wed 06:02", "Connected · not read yet", "Not connected".
    public static func status(connected: Bool, lastRead: String?) -> String {
        guard connected else { return "Not connected" }
        return "Connected \u{00B7} " + (lastRead.map { "last read " + $0 } ?? "not read yet")
    }
    /// What Uptempo reads (HealthReader.readTypes), in words.
    public static let reads = "Reads sleep and naps, heart rate, breathing rate, steps, workouts and runs, weight and body fat, VO\u{2082} max and food."
}

extension SettingsScreen {
    /// About › Version: "2026.11.30 · build 412".
    public static func versionLine(short: String, build: String) -> String { short + " \u{00B7} build " + build }
}

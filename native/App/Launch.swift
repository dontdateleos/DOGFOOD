import Foundation
import AppCore

/* Launch arguments, for screenshots and tests (debug builds only; a release build ignores them):

     -PMSample YES                 import the bundled made-up sample (spec/backup-sample.json) fresh
     -PMNow 2026-06-17T07:30:00+10:00   the app's clock stands still at this moment
     -PMTimeZone Australia/Brisbane     the zone "today" and times are read in
     -PMTheme white|black          the Studio theme, whatever studio:mode says
     -PMScreen train|fuel|recover|build|track|log|loglifts|logcooldown|rest|settings|backup|program|block|onboarding
                                   (onboarding: the first screen; firsthave: its account-or-backup
                                   choice open; firstgoal: the first question after Get started)
                                   open on this screen (onboarding: Train, launched without -PMSample
                                   and with -PMInMemory, so the store is empty and the first run shows)
                                   launch: the launch curtain held on one frame (the launch image's picture)
                                   planmid, planlow: Plan's Skills tab, or its Body tab;
                                   watchmatch, testdue: Train's watch card and test-due card (made-up records);
                                   lasttime: the log sheet's lifts with last time on each set;
                                   metricweight: Progress › Weight with the body trend
                                   goalreached: Plan's finish line with the rain held over it;
                                   notifications: Settings › Phone and watch › Notifications
                                   sampledemo: with -PMInMemory, Try with sample data loaded as the
                                   first run's link loads it (Sample data · Clear in the header)
                                   paywall: the locked paywall over Train, as after the trial
                                   (made-up A$ prices; the gate shut whatever -PMUnlocked says)
                                   splash: the studio intro held on one frame (StudioSplash.swift);
                                   settingsfoot: Settings scrolled to its foot (the studio's crest)
     -PMCurtainMs 450              with -PMScreen launch or splash: the frame this many ms in
     -PMSplash YES                 play the studio intro in a run with the sample (it is off in such runs)
     -PMInMemory YES               a store that is not kept
     -PMUnlocked YES|NO            skip the subscription gate (SubStore, AppCore AccessGate). YES by
                                   default whenever -PMScreen, -PMSample or -PMInMemory is given
                                   (screenshot and UI test runs); NO tests the gate with them

   The screenshot job passes the first four, so the screens show the sample on the day the web
   reference shots were taken. */
struct Launch {
    struct Clock {
        var fixed: Date?
        /// Set by a test or a screenshot; else the phone's, read each time so a flight changes it.
        var fixedZone: TimeZone? = nil
        var timeZone: TimeZone { fixedZone ?? .current }
        var now: Date { fixed ?? Date() }
        var day: AppDay { AppDay.current(now, timeZone: timeZone) }
    }
    var sample = false
    var inMemory = false
    var theme: StudioMode? = nil
    var screen: String? = nil
    var clock = Clock(fixed: nil)
    /// The subscription gate skipped (never in Release).
    var unlocked = false
    /// -PMScreen paywall: the gate shut, for the locked paywall's screenshot.
    var lockedShot: Bool { screen == "paywall" }

    static func read(_ d: UserDefaults = .standard) -> Launch {
        var l = Launch()
        #if DEBUG
        l.sample = d.bool(forKey: "PMSample")
        l.inMemory = d.bool(forKey: "PMInMemory")
        l.theme = d.string(forKey: "PMTheme").flatMap(StudioMode.init(rawValue:))
        l.screen = d.string(forKey: "PMScreen")
        // The first run's own screens: an empty store that is not kept, whatever else was passed.
        if ["firsthave", "firstgoal", "firstplace", "firstdone", "tourone", "tourtwo", "tourthree", "dayone", "newfuel", "newrecover", "newplan", "newprogress"].contains(l.screen ?? "") { l.sample = false; l.inMemory = true }
        if let tz = d.string(forKey: "PMTimeZone").flatMap(TimeZone.init(identifier:)) { l.clock.fixedZone = tz }
        if let s = d.string(forKey: "PMNow") { l.clock.fixed = ISO8601DateFormatter().date(from: s) }
        let shotRun = l.screen != nil || l.sample || l.inMemory
        l.unlocked = d.object(forKey: "PMUnlocked") != nil ? d.bool(forKey: "PMUnlocked") : shotRun
        #endif
        return l
    }
}

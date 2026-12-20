import Foundation
import AppCore

/* Launch arguments, for screenshots and tests (debug builds only; a release build ignores them):

     -PMSample YES                 import the bundled made-up sample (spec/backup-sample.json) fresh
     -PMNow 2026-06-17T07:30:00+10:00   the app's clock stands still at this moment
     -PMTimeZone Australia/Brisbane     the zone "today" and times are read in
     -PMTheme white|black          the Studio theme, whatever studio:mode says
     -PMScreen train|fuel|recover|build|track|log|loglifts|logcooldown|rest|settings|backup|program|block|onboarding
                                   open on this screen (onboarding: Train, launched without -PMSample
                                   and with -PMInMemory, so the store is empty and the first run shows)
                                   launch: the launch curtain held on one frame (the launch image's picture)
                                   planmid, planlow: Plan scrolled to its block, or its skills and tests;
                                   watchmatch, testdue: Train's watch card and test-due card (made-up records);
                                   lasttime: the log sheet's lifts with last time on each set;
                                   metricweight: Progress › Weight with the body trend
                                   goalreached: Plan's finish line with the rain held over it;
                                   notifications: Settings › Notifications
                                   sampledemo: with -PMInMemory, Try with sample data loaded as the
                                   first run's link loads it (Sample data · Clear in the header)
                                   paywall: Uptempo Plus's paywall over Settings (made-up A$ prices)
     -PMCurtainMs 450              with -PMScreen launch: the frame this many ms into the curtain
     -PMInMemory YES               a store that is not kept

   The screenshot job passes the first four, so the screens show the sample on the day the web
   reference shots were taken. */
struct Launch {
    struct Clock {
        var fixed: Date?
        var timeZone: TimeZone
        var now: Date { fixed ?? Date() }
        var day: AppDay { AppDay.current(now, timeZone: timeZone) }
    }
    var sample = false
    var inMemory = false
    var theme: StudioMode? = nil
    var screen: String? = nil
    var clock = Clock(fixed: nil, timeZone: .current)

    static func read(_ d: UserDefaults = .standard) -> Launch {
        var l = Launch()
        #if DEBUG
        l.sample = d.bool(forKey: "PMSample")
        l.inMemory = d.bool(forKey: "PMInMemory")
        l.theme = d.string(forKey: "PMTheme").flatMap(StudioMode.init(rawValue:))
        l.screen = d.string(forKey: "PMScreen")
        if let tz = d.string(forKey: "PMTimeZone").flatMap(TimeZone.init(identifier:)) { l.clock.timeZone = tz }
        if let s = d.string(forKey: "PMNow") { l.clock.fixed = ISO8601DateFormatter().date(from: s) }
        #endif
        return l
    }
}

import Foundation
import Engine
import StoreCore

/* EMPTY STATES. Every blank spot says when it fills in and what to do, counting real progress
   where there is something to count ("1 of 3 so far: check back Wednesday"). Short: a row's sub
   is one line on a phone. Wording follows docs/swift/WORDS.md. */
extension RecoverScreen {
    /// Mornings with sleep logged (from Apple Health or a check-in) before Charge can start: the
    /// sleep input matures at 10 nights and the score needs it 30% there.
    public static let chargeStartMornings = 3

    /// Mornings with sleep hours in the last fourteen days, and whether this morning's is in.
    public static func sleepMornings(_ r: RecordBag, _ day: AppDay) -> (n: Int, today: Bool) {
        var n = 0
        for i in 0..<14 where (r.object("entry:\(Day.shift(day.today, -i))")?.number("durationHrs") ?? 0) > 0 { n += 1 }
        return (n, (r.object("entry:\(day.today)")?.number("durationHrs") ?? 0) > 0)
    }

    /// The line under an empty Charge: how many mornings so far, and which day to look again.
    public static func chargeWaitLine(records: RecordBag, day: AppDay, health: Bool) -> String {
        let need = chargeStartMornings
        let (n, today) = sleepMornings(records, day)
        let src = health ? " from Apple Health" : ""
        if n >= need {
            return today ? "Charge needs sleep on most mornings. Keep logging and it starts soon."
                         : (health ? "Fills in when last night\u{2019}s sleep comes in. Or check in." : "Check in and it shows up here.")
        }
        // This morning still counts if it is not in yet.
        let left = need - n
        let back = Day.shift(day.today, today ? left : max(1, left - 1))
        return "Charge starts after \(need) mornings with sleep\(src). \(n) of \(need) so far: check back \(weekdayName(back))."
    }

    /// The line under an empty Sleep: where it comes from, and (without Health) to connect.
    public static func sleepWaitLine(health: Bool) -> String {
        health ? "Not in from Apple Health yet. Check in to add it." : "From Apple Health each morning. Connect, or check in."
    }
    /// The sleep card with no night in: said as the watch's only for someone whose nights come from one
    /// (Apple Health gave one in the last two weeks).
    public func noNight(health: Bool) -> String {
        guard health, last == 0, (1..<15).contains(where: { records.object("entry:\(Day.shift(day.today, -$0))")?.string("sleepSource") != nil }) else { return "Not logged" }
        return "No night from your watch"
    }
    /// The Sleep row on Charge, before last night is in.
    public static func sleepRowWait(health: Bool) -> String {
        health ? "Not in yet: check in to add it" : "From Apple Health each morning"
    }
    /// Resting heart rate with nothing read: it comes from what is worn overnight.
    public static let rhrWait = "Needs a watch or ring worn to bed"

    /// Nights whose bed and wake times are known in the last fourteen.
    public static func timedNights(_ r: RecordBag, _ day: AppDay) -> Int {
        (0..<14).filter { i in
            guard let e = r.object("entry:\(Day.shift(day.today, -i))") else { return false }
            return clockMin(e["wakeClock"]).flatMap { bedTime(e, wake: $0) } != nil
        }.count
    }
    static func timingWait(nights: Int) -> String {
        "Fills in after \(timingMinNights) timed nights \u{00B7} \(min(nights, timingMinNights)) of \(timingMinNights)"
    }
    /// Training and sleep needs three nights of sleep this week.
    static func balanceWait(nights: Int) -> String {
        "Fills in after 3 nights this week \u{00B7} \(min(nights, 3)) of 3"
    }
}

/// The app's fixed empty-state lines, kept here so they read alike and can be checked.
public enum EmptyText {
    /// Progress with nothing logged.
    public static let trends = (title: "Nothing to show yet.", line: "Fills in after a week of check-ins and sessions.")
    /// Train's week with no sets.
    public static let trainWeek = (title: "No sets yet.", line: "Fills in as you log sessions.")
    /// Muscles with nothing in range.
    public static let muscles = "Fills in as you log lifts and stretching."
    /// All sessions, empty.
    public static let history = "Fills in as you log sessions."
    /// A lift with no weights.
    public static let lift = "Fills in when you log it with a weight"
    /// Body › Injuries with none.
    public static let injuries = "None. Log an injury if something hurts"
    /// Week in review with no sessions.
    public static let review = "Fills in as you log sessions."
}

extension TrackScreen {
    /// A measure with nothing to say yet: when it fills in and where it comes from.
    public static func waitLine(_ k: Metric) -> String {
        switch k {
        case .charge: return "Fills in after \(RecoverScreen.chargeStartMornings) mornings with sleep."
        case .restingHR: return RecoverScreen.rhrWait + "."
        case .sleepHrs: return "From Apple Health or your check-in each morning."
        case .sleepDebt: return "Fills in after a few nights of sleep."
        case .weight: return "Fills in as you weigh in, here or in Apple Health."
        case .bodyFat: return "Fills in from Apple Health or Settings \u{203A} Devices & recovery \u{203A} Body metrics."
        }
    }
}

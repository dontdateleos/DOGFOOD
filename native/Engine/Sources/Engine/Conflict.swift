import Foundation

/* Two sessions on one day: conflictScore (in PlanRun.swift) is weight x weight x overlap, and a
   pair may share a day only when that is at most 1 (isLowConflictPair). Heavy legs and a
   quality run never qualify. */
extension Plan.Planner {
    func isLowConflictPair(_ a: String, _ b: String, _ wa: Double? = nil, _ wb: Double? = nil) -> Bool {
        conflictScore(.str(a), .str(b), wa.map { PV($0) } ?? .undef, wb.map { PV($0) } ?? .undef) <= 1.0
    }
}

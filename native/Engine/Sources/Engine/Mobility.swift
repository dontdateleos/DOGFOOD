import Foundation

/* The mobility assessment the plan may act on (getCurrentMobilityAssessment: scores saved on an
   older scale are set aside) and the domain order that follows from it (getPrioritizedMobilityDomains:
   goal domains still being built first, then the most restricted, with this week's covered
   domains pushed back). */
extension Plan.Planner {
    func getCurrentMobilityAssessment() -> PV? {
        guard let a = sget("settings:mobilityAssessment"), a.truthy else { return nil }
        return a["scaleVersion"] == c("MOBILITY_SCALE_VERSION") ? a : a.with(["scores": [:]])
    }
    func getPrioritizedMobilityDomains(_ activeGoalSkills: [String]) -> [String] {
        let a = getCurrentMobilityAssessment()
        let scores: PV = a.map { $0["scores"].truthy ? $0["scores"] : [:] } ?? [:]
        return prioritizedMobilityDomains(activeGoalSkills, scores: scores)
    }
}

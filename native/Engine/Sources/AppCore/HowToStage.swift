import Foundation
import Engine

/* HOW TO, what the figure shows for the fault: the words name a lift's own most common fault and
   the joint it shows at; the figures have one fault pose a movement family and view. Where a pose
   shows the same joint the words name, the figure does the fault (from the side if that view shows
   it, else from the front). Where none does, the figure keeps its right form and the joint the
   words name is ringed, so the picture never shows a different fault from the one described. */
public struct HowToStage: Equatable {
    /// The view the fault is shown in.
    public let faultView: Figures.View
    /// Whether the figure does the fault (false: right form, the joint ringed).
    public let faultPosed: Bool
    /// Nil when the words name none (a lift from the catalogue): nothing is ringed.
    public let faultJoint: Figures.Joint?
    /// A front view is offered beside the side one.
    public let hasFront: Bool

    public init(howTo: HowTo, figure: String, tables: Figures.Tables) {
        let j: Figures.Joint? = howTo.fault.joint.isEmpty ? nil : (Figures.Joint(rawValue: howTo.fault.joint) ?? .back)
        let front: Bool = tables.hasFront(figure)
        faultJoint = j
        hasFront = front && howTo.front != nil
        if j == nil { faultView = .side; faultPosed = false }
        else if tables.faultJoint(figure, view: .side) == j { faultView = .side; faultPosed = true }
        else if front, tables.faultJoint(figure, view: .front) == j { faultView = .front; faultPosed = true }
        else { faultView = .side; faultPosed = false }
    }
}

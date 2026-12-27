import Foundation

enum RepairGateAnswer {
    case refused(RepairVerdict)
    /// With what a link would cross, if anything.
    case open(RepairBlockage?)
}

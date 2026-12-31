import Foundation

struct BuildSnapshot {
    var stages: [BuildStage]
    var finished: Bool
    var failure: String?
    var cancelled: Bool
    var outputs: [BuildOutput]
    var startedAt: Date
    var finishedAt: Date?
    /// So that a new split does not move the bar back.
    var overallFloor: Double = 0
    var weights = StageWeights.measured

    var isSuccess: Bool { finished && failure == nil && !cancelled }

    var overall: Double { max(rawOverall, overallFloor) }

    var rawOverall: Double {
        var done = 0.0
        var whole = 0.0
        for stage in stages where stage.status != .skipped {
            let weight = weights[stage.id]
            whole += weight
            switch stage.status {
            case .done: done += weight
            case .running: done += weight * (stage.fraction ?? 0)
            case .pending, .skipped, .failed: break
            }
        }
        return whole > 0 ? min(1, done / whole) : 0
    }
}

import Foundation

struct StageBoardState {
    var stages: [StageID: BuildStage]
    /// So the build's bar never moves back.
    var overallHighWater = 0.0
    /// After the end nothing winding down changes a stage.
    var closed = false
}

import Foundation

struct RecoverSnapshot {
    let stage: RecoverStage
    /// Elements read so far while reading, or matched so far while matching.
    let done: Int
    /// The whole element count while matching; 0 while unknown.
    let total: Int

    var fraction: Double? {
        switch stage {
        case .matching, .placing:
            guard total > 0 else { return nil }
            return Double(done) / Double(total)
        default:
            return nil
        }
    }
}

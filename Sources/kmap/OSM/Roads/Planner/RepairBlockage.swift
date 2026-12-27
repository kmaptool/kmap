import Foundation

/// What stands between the 2 lines of a gap.
struct RepairBlockage {
    /// Metres. No link is drawn over a higher obstacle.
    static let tooHigh = 2.0

    var kind: ObstacleKind
    var word: String
    /// Metres, or nan where unknown.
    var height: Float

    var isGate: Bool { ObstacleKind.gates.contains(word) }

    var isTooHigh: Bool { height.isFinite && Double(height) > Self.tooHigh }

    /// A known height is above an unknown one.
    func isHigher(than other: RepairBlockage) -> Bool {
        guard height.isFinite else { return false }
        return !other.height.isFinite || height > other.height
    }
}

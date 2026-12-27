@testable import kmap

/// An obstacle laid out by hand.
struct PlannerObstacle {
    var kind: ObstacleKind
    var word: String
    var height: Float = .nan
    var level: Int32 = 0
    var points: [(lat: Double, lon: Double)]
}

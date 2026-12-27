@testable import kmap

/// A road laid out by hand.
struct PlannerLine {
    var id: Int64
    var points: [(lat: Double, lon: Double)]
    var level: Int32 = 0
}

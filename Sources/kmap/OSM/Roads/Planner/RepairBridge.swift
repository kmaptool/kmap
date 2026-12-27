import Foundation

/// A link over an obstacle.
struct RepairBridge {
    /// New, on the other line.
    var node: Int64
    var lat: Double
    var lon: Double
    /// The loose end.
    var end: Int64
    var word: String
    var height: Float
    var length: Double
    var middle: (lat: Double, lon: Double)
}

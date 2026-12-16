import Foundation

/// Changes to an extract. Nothing is removed.
struct RepairPlan {
    /// The new places, by node id.
    var moves: [Int64: (lat: Double, lon: Double)] = [:]
    /// By way index. A segment has the number of its first point. `along` is from 0 to 1, or
    /// `before` for a way lengthened at its start.
    var inserts: [Int32: [(segment: Int32, along: Double, node: Int64)]] = [:]
    static let before = -1.0
    /// From a node to the one that replaces it.
    var merges: [Int64: Int64] = [:]
    var bridges: [Bridge] = []
    /// The new ends of lengthened roads, on the other line.
    var extensions: [(node: Int64, lat: Double, lon: Double)] = []
    var counts: [String: Int] = [:]
    /// A line per candidate, in order, to compare with the reference implementation.
    var trace: [String] = []

    struct Bridge {
        var node: Int64  // new, on the other line
        var lat: Double
        var lon: Double
        var end: Int64  // the loose end
        var word: String
        var height: Float
        var length: Double
        var middle: (lat: Double, lon: Double)
        var way: Int32  // the way that gets `node`
        var segment: Int32
        var along: Double
    }
}

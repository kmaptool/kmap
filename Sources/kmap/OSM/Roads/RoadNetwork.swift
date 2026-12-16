import Foundation

/// Routable ways and obstacles of an extract. Flat arrays, as a country has tens of millions of
/// points.
struct RoadNetwork {
    /// Way `i` has the points `start[i]..<start[i + 1]`.
    var wayID: [Int64] = []
    var start: [Int32] = [0]
    /// From `layer`, `bridge` and `tunnel`. Only ends of the same level meet.
    var level: [Int32] = []
    var refs: [Int64] = []
    var lat: [Double] = []
    var lon: [Double] = []

    var obstacleStart: [Int32] = [0]
    var obstacleKind: [UInt8] = []
    /// The value of the tag, as "kerb" or "retaining_wall": an index in `vocabulary`.
    var obstacleWord: [UInt8] = []
    var vocabulary: [String] = []
    /// Metres, or nan where unknown.
    var obstacleHeight: [Float] = []
    var obstacleLat: [Double] = []
    var obstacleLon: [Double] = []
    /// Nodes with `noexit=yes`, not joined by the repair.
    var noExit: Set<Int64> = []
    /// Not joined by the repair either.
    var gates: Set<Int64> = []
    /// Ways with `tunnel=building_passage`. An end at the wall of the building may be joined.
    var passages: Set<Int64> = []
    /// The first id for the repair. An extract repaired before has some already.
    var freeID = InventedIDs.slice(ofRegion: 0).lowerBound

    var wayCount: Int { wayID.count }
    var obstacleCount: Int { obstacleKind.count }

    static let leastPoints = 2

    func points(of way: Int) -> Range<Int> {
        Int(start[way])..<Int(start[way + 1])
    }

    func obstacleOwning(point: Int) -> Int {
        var low = 0, high = obstacleStart.count - 1
        while low < high {
            let mid = (low + high + 1) / 2
            if Int(obstacleStart[mid]) <= point { low = mid } else { high = mid - 1 }
        }
        return low
    }

    func obstaclePoints(of obstacle: Int) -> Range<Int> {
        Int(obstacleStart[obstacle])..<Int(obstacleStart[obstacle + 1])
    }
}

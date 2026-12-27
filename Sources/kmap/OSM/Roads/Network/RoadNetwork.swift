import Foundation

/// Routable ways and obstacles of an extract. Flat arrays, as a country has tens of millions of
/// points.
struct RoadNetwork {
    static let leastPoints = 2
    static let waysPerLane = 1 << 14

    /// Way `i` has the points `start[i]..<start[i + 1]`. The roads are first.
    var wayID: [Int64] = []
    /// The last ways, which the map has a route over and which are no roads, as piers and
    /// platforms.
    var routeCount = 0
    var start: [Int32] = [0]
    /// From `layer`, `bridge` and `tunnel`. Only ends of the same level meet.
    var level: [Int32] = []
    /// See `RoadWayTags.isPlain`.
    var isPlain: [Bool] = []
    var refs: [Int64] = []
    var lat: [Double] = []
    var lon: [Double] = []

    /// The nodes of the other ways that follow the merges, as ferries and platforms.
    var followerStart: [Int] = [0]
    var followerRefs: [Int64] = []

    var obstacleStart: [Int32] = [0]
    var obstacleKind: [UInt8] = []
    /// The value of the tag, as "kerb" or "retaining_wall": an index in `vocabulary`.
    var obstacleWord: [UInt8] = []
    var vocabulary: [String] = []
    /// Metres, or nan where unknown.
    var obstacleHeight: [Float] = []
    /// As `level`.
    var obstacleLevel: [Int32] = []
    var obstacleLat: [Double] = []
    var obstacleLon: [Double] = []
    /// Nodes with `noexit=yes`, not joined by the repair.
    var noExit: Set<Int64> = []
    /// Not joined by the repair either.
    var gates: Set<Int64> = []
    /// Nodes with a barrier of any kind.
    var barriers: Set<Int64> = []
    /// Ways with `tunnel=building_passage`. An end at the wall of the building may be joined.
    var passages: Set<Int64> = []
    /// The outer ways of the multipolygons that follow the merges.
    var routeOutlines: Set<Int64> = []
    /// The longitudes begin at it, and may be past 180 deg.
    var cut = LongitudeCut(of: [])
    /// The first id for the repair. An extract repaired before has some already.
    var freeID = InventedIDs.slice(ofRegion: 0).lowerBound

    var wayCount: Int { wayID.count }
    var roadCount: Int { wayCount - routeCount }
    /// The nodes of the roads, a node of 2 roads twice.
    var roadRefs: ArraySlice<Int64> { refs[..<Int(start[roadCount])] }
    /// Those of the other routes.
    var routeRefs: ArraySlice<Int64> { refs[Int(start[roadCount])...] }
    var obstacleCount: Int { obstacleKind.count }

    func points(of way: Int) -> Range<Int> {
        Int(start[way])..<Int(start[way + 1])
    }

    func point(of end: RoadEnd) -> Int {
        end.atEnd ? Int(start[Int(end.way) + 1]) - 1 : Int(start[Int(end.way)])
    }

    mutating func addWay(_ id: Int64, _ refs: ArraySlice<Int64>, level: Int32, isPlain: Bool = false) {
        wayID.append(id)
        self.level.append(level)
        self.isPlain.append(isPlain)
        self.refs.append(contentsOf: refs)
        start.append(Int32(self.refs.count))
    }

    /// Those of a network without places yet.
    mutating func addWays(of other: RoadNetwork) throws {
        // Points have numbers of 32 bits.
        guard refs.count + other.refs.count <= Int(Int32.max) else { throw RoadNetworkTrouble.tooLarge }
        let base = Int32(refs.count)
        wayID.append(contentsOf: other.wayID)
        level.append(contentsOf: other.level)
        isPlain.append(contentsOf: other.isPlain)
        refs.append(contentsOf: other.refs)
        for end in other.start.dropFirst() { start.append(base + end) }
    }

    /// The followers with all their nodes among these, by node.
    func followers(among nodes: Set<Int64>) -> [Int64: [[Int64]]] {
        var found: [Int64: [[Int64]]] = [:]
        for (from, to) in zip(followerStart, followerStart.dropFirst()) {
            let refs = followerRefs[from..<to]
            guard refs.allSatisfy(nodes.contains) else { continue }
            for ref in Set(refs) { found[ref, default: []].append(Array(refs)) }
        }
        return found
    }

    func way(owning point: Int) -> Int { Self.owner(of: point, by: start) }

    func obstacleOwning(point: Int) -> Int { Self.owner(of: point, by: obstacleStart) }

    func obstaclePoints(of obstacle: Int) -> Range<Int> {
        Int(obstacleStart[obstacle])..<Int(obstacleStart[obstacle + 1])
    }

    /// Gives each core some of the ways at a time.
    func onEveryCore(_ body: @Sendable (Range<Int>) -> Void) {
        let ways = wayCount, perLane = Self.waysPerLane
        DispatchQueue.concurrentPerform(iterations: (ways + perLane - 1) / perLane) { lane in
            body(lane * perLane..<min(ways, (lane + 1) * perLane))
        }
    }

    private static func owner(of point: Int, by starts: [Int32]) -> Int {
        var low = 0, high = starts.count - 1
        while low < high {
            let mid = (low + high + 1) / 2
            if Int(starts[mid]) <= point { low = mid } else { high = mid - 1 }
        }
        return low
    }
}

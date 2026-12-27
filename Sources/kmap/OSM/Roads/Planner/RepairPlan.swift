import Foundation

/// Changes to an extract. Nothing is removed.
struct RepairPlan {
    /// The new places, by node id.
    var moves: [Int64: (lat: Double, lon: Double)] = [:]
    /// By way index, for the planner.
    var inserts: [Int32: [PlannedInsert]] = [:]
    /// From a node to the one that replaces it.
    var merges: [Int64: Int64] = [:]
    /// The outer ways of the multipolygons that follow the merges.
    var routeOutlines: Set<Int64> = []
    var bridges: [RepairBridge] = []
    /// The new nodes on lines: the ends of lengthened roads, and the crossings.
    var landings: [(node: Int64, lat: Double, lon: Double)] = []
    /// The repairs of this extract, in order.
    private(set) var changes: [RepairChange] = []
    var counts: [RepairVerdict: Int] = [:]
    /// The doubled nodes that are 1 now.
    var united = 0
    /// The nodes put into the lines that they are on, but for the ends.
    var attached = 0
    /// The new nodes at crossings.
    var crossed = 0
    /// In order.
    var decisions: [RepairDecision] = []

    /// The most frequent first, and by name where as many: a dictionary has no order.
    var verdicts: [(verdict: RepairVerdict, count: Int)] {
        counts.map { (verdict: $0.key, count: $0.value) }
            .sorted { ($0.count, $1.verdict.description) > ($1.count, $0.verdict.description) }
    }

    /// The new nodes of the ways, by the id of the way.
    var wayInserts: [Int64: [WayInsert]] {
        Dictionary(grouping: changes.flatMap(\.inserts), by: \.way).mapValues { $0.map(\.insert) }
    }

    /// The node in place of a merged one, or the node itself.
    func standing(_ ref: Int64) -> Int64 {
        var ref = ref
        while let next = merges[ref] { ref = next }
        return ref
    }

    /// Whether a way has a node, as mapped or as planned.
    func has(_ ref: Int64, in way: Int32, of network: RoadNetwork) -> Bool {
        network.refs[network.points(of: Int(way))].contains { standing($0) == ref }
            || hasPut(ref, into: way)
    }

    func hasPut(_ ref: Int64, into way: Int32) -> Bool {
        inserts[way]?.contains { standing($0.node) == ref } == true
    }

    /// Changes the mapped nodes, whichever extract the repair is of.
    mutating func apply(_ change: RepairChange) {
        if let (node, lat, lon) = change.move { moves[node] = (lat, lon) }
        if let merge = change.merge { merges[merge.gone] = merge.kept }
    }

    /// Adds a repair of this extract, with what is new in it.
    mutating func record(_ change: RepairChange) {
        if let bridge = change.bridge { bridges.append(bridge) }
        if let landing = change.landing { landings.append(landing) }
        changes.append(change)
    }

    /// Makes 1 substitution of a merged node enough, and brings the longitudes of a road across
    /// 180 deg back into the range.
    mutating func finish() {
        for gone in merges.keys { merges[gone] = standing(gone) }
        moves = moves.mapValues { (lat: $0.lat, lon: Self.longitude($0.lon)) }
        changes = changes.map { $0.placed(by: Self.longitude) }
        landings = changes.compactMap(\.landing)
        bridges = changes.compactMap(\.bridge)
    }

    private static func longitude(_ lon: Double) -> Double {
        lon > 180 ? lon - 360 : lon < -180 ? lon + 360 : lon
    }
}

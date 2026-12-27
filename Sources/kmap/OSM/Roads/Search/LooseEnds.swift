import Foundation

/// The ends of roads whose node is nowhere else in the roads, and those of other routes, as piers,
/// whose node is in no other way. A dead end mapped as one, `noexit=yes`, is not loose.
struct LooseEnds {
    static let perWay = 2

    /// By way, 2 each: the first point and the last.
    private(set) var isLoose: [Bool]

    /// Counted in a sorted copy of the node ids: a dictionary of them would be larger and slower.
    init(of network: RoadNetwork) {
        let ofRoads = Self.sorted(network.roadRefs), ofRoutes = Self.sorted(network.routeRefs)
        var loose = [Bool](repeating: false, count: network.wayCount * Self.perWay)
        let ways = network.wayCount
        loose.withUnsafeMutableBufferPointer { loose in
            ofRoads.withUnsafeBufferPointer { ofRoads in
                // Each lane has the slots of its own ways.
                nonisolated(unsafe) let loose = loose, ofRoads = ofRoads
                let perLane = RoadNetwork.waysPerLane
                DispatchQueue.concurrentPerform(iterations: (ways + perLane - 1) / perLane) { lane in
                    for way in lane * perLane..<min(ways, (lane + 1) * perLane) {
                        let refs = network.refs[network.points(of: way)], isRoad = way < network.roadCount
                        // Some ways list an end twice.
                        let runs = [Self.run(of: refs), Self.run(of: refs.reversed())]
                        for (slot, (ref, listed)) in runs.enumerated() where listed < refs.count {
                            let others = isRoad ? 0 : Self.count(of: ref, in: ofRoads)
                            let own =
                                isRoad
                                ? Self.count(of: ref, in: ofRoads)
                                : ofRoutes.withUnsafeBufferPointer { Self.count(of: ref, in: $0) }
                            loose[way * Self.perWay + slot] =
                                others == 0 && own == listed && !network.noExit.contains(ref)
                        }
                    }
                }
            }
        }
        isLoose = loose
    }

    static func slot(_ end: RoadEnd) -> Int { Int(end.way) * perWay + (end.atEnd ? 1 : 0) }

    /// In the order of the ways.
    func all() -> [RoadEnd] {
        isLoose.indices.compactMap { slot in
            isLoose[slot] ? RoadEnd(way: Int32(slot / Self.perWay), atEnd: slot % Self.perWay == 1) : nil
        }
    }

    mutating func forget(_ ends: [RoadEnd]) {
        for end in ends { isLoose[Self.slot(end)] = false }
    }

    private static func sorted(_ refs: ArraySlice<Int64>) -> [Int64] {
        var sorted = Array(refs)
        IDSort.sort(&sorted)
        return sorted
    }

    /// The first node, and how many times in a row.
    @inline(__always)
    private static func run(of refs: some Collection<Int64>) -> (ref: Int64, count: Int) {
        guard let first = refs.first else { return (0, 0) }
        var count = 0
        for ref in refs {
            if ref != first { break }
            count += 1
        }
        return (first, count)
    }

    @inline(__always)
    private static func count(of id: Int64, in sorted: UnsafeBufferPointer<Int64>) -> Int {
        let first = IDSearch.lowerBound(of: id, in: sorted, within: 0..<sorted.count)
        var end = first
        while end < sorted.count, sorted[end] == id { end += 1 }
        return end - first
    }
}

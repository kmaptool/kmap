import Foundation

/// Finds the crossings mapped with a node for each road, or for a road and a pier. A barrier is on
/// 1 of the roads, and a dead end is not to be joined. A loose end is repaired as such.
struct DoubledNodeSearch {
    private struct Place: Hashable {
        let lat: Int64
        let lon: Int64
    }

    private struct WayPoint {
        let way: Int
        let point: Int
    }

    /// Of an OSM coordinate.
    private static let perDegree = 1e7
    /// There and back.
    private static let pointsOfAFold = 3

    let network: RoadNetwork
    /// The nodes that stay as they are.
    let left: Set<Int64>

    /// By the kept node, the first mapped of those that meet.
    /// - Parameter near: the nodes near a line.
    func nodes(among near: [NearNode]) -> [DoubledNode] {
        let nodes = Set(near.filter(isInPlace).map { network.refs[$0.point] }).subtracting(left)
        guard !nodes.isEmpty else { return [] }
        let filter = IDFilter(nodes), found = Locked<[Place: [Int64: [WayPoint]]]>([:])
        network.onEveryCore { ways in
            var part: [(Place, Int64, WayPoint)] = []
            for way in ways {
                for point in network.points(of: way) {
                    let ref = network.refs[point]
                    guard filter.mayContain(ref), nodes.contains(ref) else { continue }
                    part.append((place(of: point), ref, WayPoint(way: way, point: point)))
                }
            }
            found.withLock { found in
                for (place, ref, point) in part { found[place, default: [:]][ref, default: []].append(point) }
            }
        }
        return found.withLock { $0 }.values.filter { $0.count > 1 }.flatMap(doubled)
            .sorted { ($0.kept, $0.gone) < ($1.kept, $1.gone) }
    }

    /// Whether a node is in the very place of a node of the line.
    func isInPlace(_ node: NearNode) -> Bool {
        let place = place(of: node.point), segment = Int(node.line.segment)
        return place == self.place(of: segment) || place == self.place(of: segment + 1)
    }

    /// - Parameter nodes: those in 1 place, with the points of each.
    private func doubled(_ nodes: [Int64: [WayPoint]]) -> [DoubledNode] {
        let ordered = nodes.keys.sorted()
        // By the first mapped of each.
        var groups = ordered.map { [$0] }
        for (at, node) in ordered.enumerated() {
            for other in ordered[..<at] {
                guard let one = nodes[node], let two = nodes[other], isCrossing(one, two),
                    let kept = groups.firstIndex(where: { $0.contains(other) }),
                    let gone = groups.firstIndex(where: { $0.contains(node) }), kept != gone,
                    !groups[kept].contains(where: { one in
                        groups[gone].contains { areBesideInAWay(nodes[one] ?? [], nodes[$0] ?? []) }
                    })
                else { continue }
                groups[min(kept, gone)] += groups[max(kept, gone)]
                groups.remove(at: max(kept, gone))
            }
        }
        return groups.flatMap { group in
            let kept = group.min() ?? group[0]
            return group.filter { $0 != kept }.map { DoubledNode(gone: $0, kept: kept) }
        }
    }

    private func isCrossing(_ one: [WayPoint], _ other: [WayPoint]) -> Bool {
        let levels = Set(one.map { network.level[$0.way] })
        return other.contains { levels.contains(network.level[$0.way]) }
    }

    /// Whether a way goes from one to the other without leaving the place, or there and back.
    private func areBesideInAWay(_ one: [WayPoint], _ other: [WayPoint]) -> Bool {
        one.contains { a in
            other.contains { b in
                guard a.way == b.way else { return false }
                let between = min(a.point, b.point)...max(a.point, b.point)
                return between.count <= Self.pointsOfAFold || between.allSatisfy { place(of: $0) == place(of: a.point) }
            }
        }
    }

    private func place(of point: Int) -> Place {
        Place(
            lat: Int64((network.lat[point] * Self.perDegree).rounded()),
            lon: Int64((network.lon[point] * Self.perDegree).rounded())
        )
    }
}

import Foundation

/// Finds the places where ways meet without a common node. A loose end is repaired as such, a
/// barrier is on 1 of the roads, and a dead end is not to be joined.
struct OnePlaceSearch {
    let network: RoadNetwork
    let loose: LooseEnds
    /// Metres. The repair of a loose end reaches as far.
    let limit: Double
    /// The ways past it are not all in the extract.
    var outline: RegionOutline?
    var shouldStop: @Sendable () -> Bool = { false }

    func find() -> OnePlace {
        let bands = RoadBand.all(of: network)
        let near = NearNodeSearch(network: network, bands: bands, shouldStop: shouldStop).nodes().filter {
            isJudged(place($0.point))
        }
        let crossings = RoadCrossingSearch(network: network, bands: bands, shouldStop: shouldStop).crossings().filter {
            isJudged($0.place)
        }
        guard !near.isEmpty || !crossings.isEmpty else { return OnePlace() }
        let ends = Set(loose.all().map { network.refs[network.point(of: $0)] })
        let marked = network.barriers.union(network.noExit), left = ends.union(marked)
        let doubled = DoubledNodeSearch(network: network, left: left)
        var known = Set<[Int64]>()
        let touching = near.filter { node in
            let ref = network.refs[node.point]
            return !doubled.isInPlace(node) && !left.contains(ref) && isOfRoads(node) && !contains(node)
                && !isBesideOne(of: left, node)
                && known.insert([ref, Int64(node.line.way)]).inserted
        }
        let raised = nodesOffTheGround()
        let open = crossings.filter { !hasNode($0, among: marked) && !leavesTheGround($0, at: raised) }
        return OnePlace(
            doubled: doubled.nodes(among: near),
            touching: touching,
            crossings: open.filter { !hasLooseEnd($0) },
            crossingsAtEnds: open.filter(hasLooseEnd)
        )
    }

    /// A pier on a pier is no matter of roads.
    private func isOfRoads(_ node: NearNode) -> Bool {
        let way = network.way(owning: node.point), line = Int(node.line.way)
        return min(way, line) < network.roadCount && network.level[way] == network.level[line]
    }

    private func contains(_ node: NearNode) -> Bool {
        network.refs[network.points(of: Int(node.line.way))].contains(network.refs[node.point])
    }

    private func isJudged(_ place: (lat: Double, lon: Double)) -> Bool {
        outline?.contains(lat: place.lat, lon: place.lon) != false
    }

    /// Whether 1 of the roads has a node in the place, or a marked one by it.
    private func hasNode(_ crossing: RoadCrossing, among marked: Set<Int64>) -> Bool {
        [crossing.first.segment, crossing.other.segment].flatMap { [Int($0), Int($0) + 1] }.contains { point in
            let distance = metres(point, crossing.place)
            return distance <= RepairGap.touching || distance <= RepairGap.slip && marked.contains(network.refs[point])
        }
    }

    /// Those of bridges, tunnels and layers.
    private func nodesOffTheGround() -> Set<Int64> {
        var nodes = Set<Int64>()
        for (way, level) in network.level.enumerated() where level != RoadLevel.ground {
            nodes.formUnion(network.refs[network.points(of: way)])
        }
        return nodes
    }

    /// Whether a bridge or a tunnel begins where 1 of the segments ends: the other road may go under
    /// it or over it.
    private func leavesTheGround(_ crossing: RoadCrossing, at raised: Set<Int64>) -> Bool {
        [crossing.first.segment, crossing.other.segment].flatMap { [Int($0), Int($0) + 1] }.contains {
            raised.contains(network.refs[$0])
        }
    }

    /// Whether 1 of the roads stops just past the other.
    private func hasLooseEnd(_ crossing: RoadCrossing) -> Bool {
        [crossing.first.way, crossing.other.way].contains { way in
            [false, true].map { RoadEnd(way: way, atEnd: $0) }.contains { end in
                loose.isLoose[LooseEnds.slot(end)] && metres(network.point(of: end), crossing.place) <= limit
            }
        }
    }

    /// Whether the line has such a node in this place, by which it is judged.
    private func isBesideOne(of left: Set<Int64>, _ node: NearNode) -> Bool {
        [Int(node.line.segment), Int(node.line.segment) + 1].contains { point in
            left.contains(network.refs[point]) && metres(point, place(node.point)) <= RepairGap.slip
        }
    }

    private func place(_ point: Int) -> (lat: Double, lon: Double) { (network.lat[point], network.lon[point]) }

    private func metres(_ point: Int, _ place: (lat: Double, lon: Double)) -> Double {
        GroundMetres.distance(
            place.lat,
            place.lon,
            network.lat[point],
            network.lon[point],
            GroundMetres.perLonDegree(at: place.lat)
        )
    }
}

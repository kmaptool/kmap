import Foundation

/// Reads the water of an extract in 3 passes: relations, ways, nodes. Relations come last in a
/// file, so the ways of a lake are not known before a pass over them.
struct WaterScan {
    private enum Step: Hashable, Sendable {
        case relations, ways, nodes, rings
    }

    /// Seconds on Germany.
    private static let course = ProgressCourse<Step>([
        (.relations, 8.7), (.ways, 5.8), (.nodes, 2.7), (.rings, 1.0)
    ])

    let url: URL
    var shouldStop: () -> Bool = { false }
    var progress = ProgressReport.silent

    func bodies() throws -> WaterBodies {
        var relations = WaterRelations()
        try reader(.relations).readInOrder(make: { WaterRelations() }) { part in
            relations.relations.append(contentsOf: part.relations)
            part.relations.removeAll(keepingCapacity: true)
        }
        let members = relations.ways
        var ways = WaterWays(members: [])
        try reader(.ways).readInOrder(make: { WaterWays(members: members) }) { part in
            ways.absorb(part)
            part = WaterWays(members: members)
        }
        guard !ways.refs.isEmpty else {
            progress(1)
            return WaterBodies()
        }
        let places = try NodePlacesReader(reader: reader(.nodes)).places(of: IDSort.unique(of: [ways.refs]))
        let bodies = bodies(of: relations, ways, at: places)
        progress(1)
        return bodies
    }

    private func reader(_ step: Step) -> PBFReader {
        PBFReader(url: url, shouldStop: shouldStop, progress: progress.part(step, of: Self.course))
    }

    private func bodies(of relations: WaterRelations, _ ways: WaterWays, at places: NodePlaces) -> WaterBodies {
        var bodies = WaterBodies()
        func ring(_ nodes: some Sequence<Int64>, _ part: WaterRingPart) -> WaterRing {
            var points: [Float] = []
            for place in nodes.lazy.compactMap(places.place) {
                points.append(Float(place.lat))
                points.append(Float(place.lon))
            }
            return WaterRing(points: points, part: part)
        }
        var numbers: [Int64: Int] = [:]
        for (way, id) in ways.ids.enumerated() { numbers[id] = way }
        var filled = Set<Int>()
        for (id, members) in relations.relations {
            func rings(ofIslands isIsland: Bool) -> RingAssembly {
                RingAssembly(
                    joining: members.filter { $0.isIsland == isIsland }
                        .compactMap { numbers[$0.way].map(ways.nodes) }
                )
            }
            let islands = rings(ofIslands: true), cut = islands.open.map { $0 + $0.prefix(1) }
            let nesting = WaterNesting(
                rings: rings(ofIslands: false).closed,
                islands: islands.closed + cut
            ) { ring($0, .shore(id)) }
            for shore in nesting.shores { bodies.add(ring(shore, .shore(id))) }
            for island in islands.closed + nesting.unnamed { bodies.add(ring(island, .island(id))) }
            for island in cut { bodies.add(ring(island, .cutIsland(id))) }
            filled.formUnion(ponds(among: members.compactMap { numbers[$0.way] }, of: ways, in: nesting.shores))
        }
        // A shore with water tags of its own is not filled again: that would flood the islands.
        for way in ways.isPond.indices where ways.isPond[way] && !filled.contains(way) {
            bodies.add(ring(ways.nodes(of: way), .pond))
        }
        return bodies
    }

    /// The ways that are water by their own tags and make a shore alone.
    private func ponds(among members: [Int], of ways: WaterWays, in shores: [[Int64]]) -> [Int] {
        let ponds = members.filter { ways.isPond[$0] }
        guard !ponds.isEmpty else { return [] }
        let shores = Set(shores)
        return ponds.filter {
            let nodes = ways.nodes(of: $0)
            // Of 2 ways round the same water the assembly keeps 1.
            return shores.contains(nodes) || shores.contains(nodes.reversed())
        }
    }
}

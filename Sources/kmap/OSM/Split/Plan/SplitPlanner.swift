import Foundation

/// Plans what is written beyond its own tile. A class, so that its gigabytes of tables can be freed
/// on another thread.
final class SplitPlanner {
    private enum Step { case sweep, refs, rings, fill, spread, place }

    /// Weighted by seconds on the Netherlands and Belgium.
    private static let course = ProgressCourse<Step>([
        (.sweep, 4.8), (.refs, 3.7), (.rings, 0.7), (.fill, 0.3), (.spread, 3.0), (.place, 0.3)
    ])

    private let inputs: SplitInputs
    private let nodes: NodeAreas
    private let areas: [TileArea]
    private let shapeOverlap: Int32
    private let crossed: CrossedTiles
    private let log: (String) -> Void

    private var swept: WaySweep
    private var carried: CarriedRelations
    private var refs: [Int64: [Int64]] = [:]
    private var coords = RingCoords(ids: [])

    private init(
        _ inputs: SplitInputs,
        swept: WaySweep,
        nodes: NodeAreas,
        areas: [TileArea],
        shapeOverlap: Int32,
        log: @escaping (String) -> Void
    ) {
        self.inputs = inputs
        self.nodes = nodes
        self.areas = areas
        self.shapeOverlap = shapeOverlap
        crossed = CrossedTiles(areas: areas, shapeOverlap: shapeOverlap, sets: swept.sets)
        self.log = log
        self.swept = swept
        carried = CarriedRelations(among: swept.relations)
    }

    static func plan(
        _ inputs: SplitInputs,
        nodes: NodeAreas,
        areas: [TileArea],
        shapeOverlap: Int32 = TileOverlap.shape,
        log: @escaping (String) -> Void,
        report: ProgressReport = .silent
    ) throws -> SplitPlan {
        var clock = StepClock(indent: "  ", atLeast: 0.05, log: log)
        // A scope of its own, so the reference handed over is the last.
        let (plan, handoff) = try { () -> (SplitPlan, Unmanaged<SplitPlanner>) in
            let planner = SplitPlanner(
                inputs,
                swept: try WaySweep.read(inputs, nodes: nodes, report: report.part(.sweep, of: course)),
                nodes: nodes,
                areas: areas,
                shapeOverlap: shapeOverlap,
                log: log
            )
            clock.took("swept for spanning ways and relations")
            return (try planner.makePlan(clock: &clock, report: report), Unmanaged.passRetained(planner))
        }()
        // Freeing takes long.
        nonisolated(unsafe) let tables = handoff
        DispatchQueue.global(qos: .background).async { tables.release() }
        clock.took("handed the tables over")
        return plan
    }

    private func makePlan(clock: inout StepClock, report: ProgressReport) throws -> SplitPlan {
        func step(_ step: Step) -> ProgressReport { report.part(step, of: Self.course) }
        log(
            "\(swept.spanningCount) way(s) span tiles, \(swept.relations.count) relation(s) held,"
                + " \(swept.sets.count - 1) distinct tile set(s) between them"
        )
        var plan = SplitPlan()
        plan.wayTiles = swept.takeSpanning()
        var members: [NodeClaim] = []

        refs = try readRefs(spanning: plan.wayTiles, report: step(.refs))
        clock.took("read the way refs")

        coords = try RingCoordsReader(inputs: inputs, log: log).read(
            ringNodes(wayTiles: plan.wayTiles),
            report: step(.rings)
        )
        clock.took("read the ring coordinates")

        carried.follow(claimCrossed(for: &plan.wayTiles), of: swept.relations)
        clock.took("found the tiles crossed without a node")

        carried.claim(ringClaims())
        clock.took("filled the rings")

        carryMembers(into: &plan.wayTiles, and: &members)
        step(.fill)(1)
        clock.took("carried the members")

        plan.nodeTiles = NodeSpread.spread(
            plan.wayTiles,
            refs: refs,
            members: members,
            naming: &swept.sets,
            report: step(.spread)
        )
        clock.took("spread the tiles onto the nodes")

        plan.relationTiles = placeRelations(wayTiles: plan.wayTiles)
        // Every copy is written where the 1 that counts is.
        for (id, tile) in swept.repeated where plan.wayTiles[id] == nil {
            plan.wayTiles[id] = swept.sets.intern([tile])
        }
        plan.sets = swept.sets.packed()
        step(.place)(1)
        clock.took("placed the relations")
        return plan
    }

    private func readRefs(spanning: [Int64: Int32], report: ProgressReport) throws -> [Int64: [Int64]] {
        var ways = Set(spanning.keys)
        for id in carried.ids { ways.formUnion(swept.relations[id]?.memberWays ?? []) }
        let wanted = WantedIDs(ways)
        let lastStands = inputs.lastStands
        var refs: [Int64: [Int64]] = [:]
        for index in inputs.indices {
            try inputs.reader(index, reporting: report).readInOrder(
                make: { WayRefsScan(wanted: wanted, lastStands: lastStands) }
            ) { scan in
                refs.merge(scan.refs) { first, last in lastStands ? last : first }
                scan.clear()
            }
        }
        return refs
    }

    /// And those of the ways that may cross more tiles. Sorted and unique.
    private func ringNodes(wayTiles: [Int64: Int32]) -> [Int64] {
        let ways = carried.filling.flatMap { swept.relations[$0]?.memberWays ?? [] }
        let crossing = swept.spans.compactMap { id, span in
            wayTiles[id].map { crossed.nodes(of: span, in: $0, refs: refs[id] ?? []) }
        }
        return IDSort.unique(of: ways.compactMap { refs[$0] } + crossing)
    }

    /// - Returns: by way, the tiles that it crosses without a node there.
    private func claimCrossed(for wayTiles: inout [Int64: Int32]) -> [Int64: Set<UInt16>] {
        let spans = Array(swept.spans)
        let sets = spans.map { wayTiles[$0.key] ?? TileSets.empty }
        let found = Lanes.map(spans.count, lanes: Machine.workers) { at in
            crossed.tiles(of: spans[at].value, in: sets[at], refs: refs[spans[at].key] ?? [], coords: coords)
        }
        var crossing: [Int64: Set<UInt16>] = [:]
        for ((id, span), more) in zip(spans, found) where !more.isEmpty {
            wayTiles[id] = swept.sets.intern(span.tiles.union(more))
            crossing[id] = more
        }
        log("\(crossing.count) way(s) crossing a tile without a node in it")
        return crossing
    }

    private func ringClaims() -> [Set<UInt16>] {
        RingClaims(
            relations: swept.relations,
            refs: refs,
            coords: coords,
            areas: areas,
            shapeOverlap: shapeOverlap
        ).tiles(of: carried.filling)
    }

    private func carryMembers(into wayTiles: inout [Int64: Int32], and members: inout [NodeClaim]) {
        for id in carried.ids {
            guard let record = swept.relations[id], let tiles = carried.tiles[id], !tiles.isEmpty else { continue }
            let set = swept.sets.intern(tiles)
            for way in record.memberWays {
                let had = wayTiles[way] ?? set
                wayTiles[way] = had == set ? set : swept.sets.intern(tiles.union(swept.sets[had]))
            }
            members.append(NodeClaim(nodes: record.memberNodes, set: set))
        }
    }

    private func placeRelations(wayTiles: [Int64: Int32]) -> [Int64: Int32] {
        RelationPlacer(
            relations: swept.relations,
            carriedTiles: carried.tiles,
            ways: WayTiles(several: wayTiles, one: swept.ways.one),
            nodes: nodes,
            tileCount: areas.count
        ).place(naming: &swept.sets)
    }
}

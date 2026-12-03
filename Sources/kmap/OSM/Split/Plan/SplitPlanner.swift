import Foundation

/// Works out what is written beyond the tile it lies in.
///
/// A class so that its gigabytes of tables can be freed on another thread.
final class SplitPlanner {
    private enum Step { case sweep, refs, rings, fill, spread, place }

    /// Weighted by seconds on Germany.
    private static let course = ProgressCourse<Step>([
        (.sweep, 8.7), (.refs, 7.6), (.rings, 1.4), (.fill, 1.3), (.spread, 12.2), (.place, 1.5)
    ])

    private let inputs: SplitInputs
    private let nodes: NodeAreas
    private let areas: [TileArea]
    private let shapeOverlap: Int32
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
        var extra = ExtraTilesBuilder()

        refs = try readRefs(spanning: plan.wayTiles, report: step(.refs))
        clock.took("read the way refs")

        coords = try RingCoordsReader(inputs: inputs, log: log).read(ringNodes(), report: step(.rings))
        clock.took("read the ring coordinates")

        carried.claim(ringClaims())
        clock.took("filled the rings")

        carryMembers(into: &plan.wayTiles, and: &extra)
        step(.fill)(1)
        clock.took("carried the members")

        plan.nodeTiles = NodeSpread.spread(
            plan.wayTiles,
            refs: refs,
            adding: &extra,
            naming: &swept.sets,
            report: step(.spread)
        )
        clock.took("spread the tiles onto the nodes")

        plan.relationTiles = placeRelations(wayTiles: plan.wayTiles)
        plan.sets = swept.sets.packed()
        step(.place)(1)
        clock.took("placed the relations")
        return plan
    }

    private func readRefs(spanning: [Int64: Int32], report: ProgressReport) throws -> [Int64: [Int64]] {
        var ways = Set(spanning.keys)
        for id in carried.ids { ways.formUnion(swept.relations[id]?.memberWays ?? []) }
        let wanted = WantedIDs(ways)
        var refs: [Int64: [Int64]] = [:]
        for index in inputs.indices {
            try inputs.reader(index, reporting: report).readInOrder(make: { WayRefsScan(wanted: wanted) }) { scan in
                refs.merge(scan.refs) { first, _ in first }
                scan.clear()
            }
        }
        return refs
    }

    /// Sorted and unique.
    private func ringNodes() -> [Int64] {
        let ways = carried.filling.flatMap { swept.relations[$0]?.memberWays ?? [] }
        return IDSort.unique(of: ways.compactMap { refs[$0] })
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

    private func carryMembers(into wayTiles: inout [Int64: Int32], and extra: inout ExtraTilesBuilder) {
        for id in carried.ids {
            guard let record = swept.relations[id], let tiles = carried.tiles[id], !tiles.isEmpty else { continue }
            let set = swept.sets.intern(tiles)
            for way in record.memberWays {
                let had = wayTiles[way] ?? set
                wayTiles[way] = had == set ? set : swept.sets.intern(tiles.union(swept.sets[had]))
            }
            for node in record.memberNodes { extra.add(node, set: set) }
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

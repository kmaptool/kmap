import Foundation

/// The plan as it is made, and the routes with its changes.
struct RepairEdits {
    /// The one on the other line and the middle.
    private static let nodesPerBridge: Int64 = 2

    let network: RoadNetwork
    /// The first id for new nodes.
    let firstID: Int64
    var plan = RepairPlan()
    var graph: LocalGraph
    /// Ends that were repaired, and nodes put into a line. Such a node joins 2 lines and is not
    /// loose for a third.
    private(set) var placed = Set<Int64>()
    /// Those put into a line, which would bend with them.
    private var attached = Set<Int64>()
    /// The loose ends of roads, by mapped node.
    private let ends: [Int64: [RoadEnd]]
    /// The nodes merged into a node.
    private var absorbed: [Int64: [Int64]] = [:]
    /// The ways that follow the merges, by node.
    private let followers: [Int64: [[Int64]]]
    /// The nodes of the ways whose ends are merged in a node.
    private var merged: [Int64: [[Int64]]] = [:]
    /// Merged nodes that are barriers of another extract.
    private var barriers: Set<Int64> = []

    /// - Parameters:
    ///   - ends: those that may be repaired.
    ///   - earlier: the repairs of the regions before. What they changed is as mapped.
    init(
        network: RoadNetwork,
        graph: LocalGraph,
        firstID: Int64,
        ends: [RoadEnd] = [],
        followers: [Int64: [[Int64]]] = [:],
        earlier: [RepairChange] = []
    ) {
        self.network = network
        self.followers = followers
        self.ends = Dictionary(grouping: ends) { network.refs[network.point(of: $0)] }
        self.graph = graph
        self.firstID = firstID
        let ways = Self.ways(of: network, in: earlier)
        for change in earlier { apply(change.placed(by: network.cut.placed), to: ways) }
    }

    private var nextID: Int64 {
        firstID + Int64(plan.bridges.count + plan.landings.count) * Self.nodesPerBridge
    }

    /// Whether a route leads round the gap to the landing. Nobody sees a gap within the slip: only
    /// a way as short is one round it.
    mutating func hasWayRound(_ gap: RepairGap) -> Bool {
        let (a, b) = gap.landing.joints
        let rests = (gap.metres(gap.landing.place, a.place), gap.metres(gap.landing.place, b.place))
        let cap = gap.distance > RepairGap.slip ? LocalGraph.longestDetour : gap.distance + RepairGap.slip
        return graph.detour(from: gap.ref, to: (a.ref, b.ref), rests: rests, cap: cap) != nil
    }

    /// Lengthens the way to the other line. The end stays on its obstacle.
    mutating func extend(_ gap: RepairGap) {
        // A node of the other line in this place is used, not a second one made.
        let joint = gap.landing.joint, node = joint?.ref ?? nextID, place = gap.landing.place
        let end = gap.candidate.end, own = network.points(of: Int(end.way))
        var change = RepairChange(end: gap.ref)
        let insert = self.insert(
            node,
            into: end.way,
            segment: end.atEnd ? own.count - 1 : 0,
            place: end.atEnd ? .at(1) : .before
        )
        change.inserts = [(network.wayID[Int(end.way)], insert, place.lat, place.lon)]
        // Without the link in the graph, the next end in the row would have no route.
        change.links = [(gap.ref, node, gap.distance)]
        if joint == nil {
            change.landing = (node: node, lat: place.lat, lon: place.lon)
            put(node, into: gap.candidate.line.way, segment: Int(gap.offset), at: gap.landing, &change)
        }
        make(change, at: gap)
    }

    /// Adds a link over the obstacle, to a new node on the other line.
    mutating func bridge(_ gap: RepairGap, over hit: RepairBlockage) {
        let node = nextID, place = gap.landing.place
        var change = RepairChange(end: gap.ref)
        change.bridge = RepairBridge(
            node: node,
            lat: place.lat,
            lon: place.lon,
            end: gap.ref,
            word: hit.word,
            height: hit.height,
            length: gap.distance,
            middle: ((gap.here.lat + place.lat) / 2, (gap.here.lon + place.lon) / 2)
        )
        change.links = [(gap.ref, node, gap.distance)]
        put(node, into: gap.candidate.line.way, segment: Int(gap.offset), at: gap.landing, &change)
        make(change, at: gap)
    }

    /// The loose ends of roads that move with a node.
    func roads(at ref: Int64) -> [RoadEnd] {
        ([ref] + (absorbed[ref] ?? [])).flatMap { ends[$0] ?? [] }
    }

    /// Whether the end was moved or put into a line before. Another move would bend that line.
    func isFixed(_ ref: Int64) -> Bool { plan.moves[ref] != nil || attached.contains(ref) }

    /// Where an end and the loose end of the other line meet: halfway, or at the first where that
    /// is fixed.
    func meeting(_ gap: RepairGap, withPoint point: Int) -> (lat: Double, lon: Double) {
        if isFixed(gap.ref) { return gap.here }
        return ((gap.here.lat + network.lat[point]) / 2, (gap.here.lon + network.lon[point]) / 2)
    }

    /// The 2 ends become 1 node. A barrier stays on its road.
    mutating func merge(_ gap: RepairGap, withPoint point: Int) {
        let partner = network.refs[point], there = (lat: network.lat[point], lon: network.lon[point])
        let keepsPartner = isBarrier(partner) && !isBarrier(gap.ref)
        let (kept, gone) = keepsPartner ? (partner, gap.ref) : (gap.ref, partner)
        var change = RepairChange(end: gap.ref)
        change.merge = RepairMerge(
            gone: gone,
            kept: kept,
            isBarrier: isBarrier(kept),
            ways: ways(merging: gap, withPoint: point)
        )
        if isFixed(gap.ref) || gap.metres(gap.here, there) > RepairGap.touching {
            let place = meeting(gap, withPoint: point)
            change.move = (node: kept, lat: place.lat, lon: place.lon)
        }
        change.links = [(gone, kept, 0)]
        make(change, at: gap)
    }

    /// 2 nodes in 1 place become 1, which a region before may have done. One that it made a barrier
    /// or fixed stays as it is.
    mutating func unite(_ node: DoubledNode) {
        let nodes = [plan.standing(node.kept), plan.standing(node.gone)]
        let kept = nodes.first(where: isBarrier) ?? nodes.first(where: isFixed) ?? nodes[0]
        guard let gone = nodes.first(where: { $0 != kept }), !isBarrier(gone), !isFixed(gone) else { return }
        let ways = [node.gone, node.kept].flatMap { followers[$0] ?? [] }
        guard !folds(ways, at: nodes) else { return }
        var change = RepairChange(end: kept)
        change.merge = RepairMerge(gone: gone, kept: kept, isBarrier: isBarrier(kept), ways: ways)
        change.links = [(gone, kept, 0)]
        apply(change, to: [:])
        plan.record(change)
        plan.united += 1
    }

    /// Whether a merge would leave a way with 1 node, be it of this gap or of one merged before.
    func wouldFold(_ gap: RepairGap, withPoint point: Int) -> Bool {
        let ends = [gap.ref, network.refs[point]]
        return folds(ways(merging: gap, withPoint: point) + ends.flatMap { merged[$0] ?? [] }, at: ends)
    }

    /// Puts the end into the other line, moved onto it where it is short.
    mutating func attach(_ gap: RepairGap) {
        var change = RepairChange(end: gap.ref)
        if gap.distance > RepairGap.touching {
            let place = gap.landing.place
            change.move = (node: gap.ref, lat: place.lat, lon: place.lon)
        }
        put(gap.ref, into: gap.candidate.line.way, segment: Int(gap.offset), at: gap.landing, &change)
        make(change, at: gap)
    }

    /// Puts a node into the line that it is on, where a region before has not done so.
    mutating func attach(_ node: NearNode) {
        let ref = plan.standing(network.refs[node.point]), way = node.line.way, points = network.points(of: Int(way))
        guard !plan.has(ref, in: way, of: network) else { return }
        let line = RepairSegment(of: way, from: Int(node.line.segment), in: network, after: plan)
        let here = plan.moves[ref] ?? (network.lat[node.point], network.lon[node.point])
        let landing = line.landing(from: here, GroundMetres.perLonDegree(at: here.lat))
        guard landing.distance <= RepairGap.touching else { return }
        var change = RepairChange(end: ref)
        put(ref, into: way, segment: Int(node.line.segment) - points.lowerBound, at: landing, &change)
        apply(change, to: [network.wayID[Int(way)]: [way]])
        plan.record(change)
        plan.attached += 1
    }

    /// Puts a node into both roads of a crossing: that of another crossing in this place, or a new
    /// one. Not where they have met before.
    mutating func join(_ crossing: RoadCrossing) {
        let sides = [crossing.first, crossing.other]
        let lines = sides.map { RepairSegment(of: $0.way, from: Int($0.segment), in: network, after: plan) }
        let kx = GroundMetres.perLonDegree(at: crossing.place.lat)
        guard let place = lines[0].crossing(of: lines[1], kx), !meet(crossing, at: place) else { return }
        let landings = lines.map { $0.landing(from: place, kx) }, joints = landings.map { $0.jointInPlace(kx) }
        // 2 nodes in the place are of 2 changes before.
        guard joints.contains(where: { $0 == nil }) else { return }
        let node = joints.compactMap { $0?.ref }.first ?? nextID
        var change = RepairChange(end: node)
        if joints.allSatisfy({ $0 == nil }) { change.landing = (node: node, lat: place.lat, lon: place.lon) }
        for (side, (landing, joint)) in zip(sides, zip(landings, joints)) where joint == nil {
            let start = network.points(of: Int(side.way)).lowerBound
            put(node, into: side.way, segment: Int(side.segment) - start, at: landing, &change)
        }
        let ways = Set(sides.map(\.way))
        apply(change, to: Dictionary(grouping: ways) { network.wayID[Int($0)] })
        plan.record(change)
        if change.landing != nil { plan.crossed += 1 }
    }

    /// Whether a loose end can be merged into another: not changed yet, nor a gate.
    func isFree(_ ref: Int64) -> Bool {
        plan.moves[ref] == nil && !network.gates.contains(ref) && plan.merges[ref] == nil && !placed.contains(ref)
    }

    func isBarrier(_ ref: Int64) -> Bool { network.barriers.contains(ref) || barriers.contains(ref) }

    private func folds(_ ways: [[Int64]], at nodes: [Int64]) -> Bool {
        ways.contains { way in way.allSatisfy { nodes.contains(plan.standing($0)) } }
    }

    /// Whether 2 roads have a common node within the slip of a place.
    private func meet(_ crossing: RoadCrossing, at place: (lat: Double, lon: Double)) -> Bool {
        let kx = GroundMetres.perLonDegree(at: place.lat)
        func nodes(of way: Int32) -> Set<Int64> {
            let mapped = network.points(of: Int(way)).map { point in
                let ref = plan.standing(network.refs[point])
                return (ref, plan.moves[ref] ?? (network.lat[point], network.lon[point]))
            }
            let put = (plan.inserts[way] ?? []).map { (plan.standing($0.node), $0.at) }
            return Set(
                (mapped + put).filter { _, at in
                    GroundMetres.distance(place.lat, place.lon, at.lat, at.lon, kx) <= RepairGap.slip
                }.map(\.0)
            )
        }
        return !nodes(of: crossing.first.way).isDisjoint(with: nodes(of: crossing.other.way))
    }

    /// Between the joints of the landing, and so in the graph too.
    private func put(
        _ node: Int64,
        into way: Int32,
        segment: Int,
        at landing: RepairLanding,
        _ change: inout RepairChange
    ) {
        let here = landing.place
        let insert = insert(node, into: way, segment: segment, place: .at(landing.along))
        change.inserts.append((network.wayID[Int(way)], insert, here.lat, here.lon))
        let kx = GroundMetres.perLonDegree(at: here.lat)
        for joint in [landing.joints.0, landing.joints.1] {
            let there = joint.place
            change.links.append(
                (node, joint.ref, GroundMetres.distance(here.lat, here.lon, there.lat, there.lon, kx))
            )
        }
    }

    /// By node: an extract may lack points of a way, and the network does not number them.
    private func insert(_ node: Int64, into way: Int32, segment: Int, place: InsertPlace) -> WayInsert {
        let refs = network.refs[network.points(of: Int(way))]
        return WayInsert(node, at: refs.startIndex + segment, of: refs, place: place)
    }

    private mutating func make(_ change: RepairChange, at gap: RepairGap) {
        // A loop has 1.
        let ways = Set([gap.candidate.end.way, gap.candidate.line.way])
        apply(change, to: Dictionary(grouping: ways) { network.wayID[Int($0)] })
        plan.record(change)
    }

    /// - Parameter ways: the numbers of the ways, by id.
    private mutating func apply(_ change: RepairChange, to ways: [Int64: [Int32]]) {
        plan.apply(change)
        for (id, insert, lat, lon) in change.inserts {
            for way in ways[id] ?? [] {
                let refs = network.refs[network.points(of: Int(way))]
                guard let start = insert.start(in: refs) else { continue }
                let segment = Int32(start - refs.startIndex)
                plan.inserts[way, default: []].append(
                    PlannedInsert(segment: segment, place: insert.place, node: insert.node, at: (lat, lon))
                )
            }
        }
        for (a, b, metres) in change.links { graph.link(a, b, metres) }
        guard let merge = change.merge else {
            let put = change.inserts.map(\.insert.node)
            placed.formUnion(put + [change.end])
            attached.formUnion(put)
            return
        }
        if merge.isBarrier { barriers.insert(merge.kept) }
        absorbed[merge.kept, default: []] += [merge.gone] + (absorbed[merge.gone] ?? [])
        merged[merge.kept, default: []].append(
            contentsOf: (merged[merge.gone] ?? []) + merge.ways
        )
    }

    /// The mapped nodes of the 2 ways, and of those that follow their ends.
    private func ways(merging gap: RepairGap, withPoint point: Int) -> [[Int64]] {
        [gap.candidate.end.way, gap.candidate.line.way].map { Array(network.refs[network.points(of: Int($0))]) }
            + [network.refs[gap.at], network.refs[point]].flatMap { followers[$0] ?? [] }
    }

    /// The numbers of the ways that the repairs put nodes into, by id.
    private static func ways(of network: RoadNetwork, in changes: [RepairChange]) -> [Int64: [Int32]] {
        let ids = Set(changes.flatMap { $0.inserts.map(\.way) }), filter = IDFilter(ids)
        var found: [Int64: [Int32]] = [:]
        guard !ids.isEmpty else { return found }
        for (way, id) in network.wayID.enumerated() where filter.mayContain(id) && ids.contains(id) {
            found[id, default: []].append(Int32(way))
        }
        return found
    }
}

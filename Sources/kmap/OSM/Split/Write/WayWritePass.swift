import Foundation

struct WayWritePass: OSMSink {
    let wantedParts: OSMParts = [.ways, .relations]
    /// For 1 input.
    private(set) var buckets: TileBuckets<PBFWriter.WayChunk>
    /// For several inputs, where repeats are dropped 1 by 1.
    private(set) var singles: [(way: PBFWriter.Way, target: WayTarget)] = []
    /// `set` is a number in the plan.
    private(set) var relations: [(relation: PBFWriter.Relation, set: Int)] = []

    private let nodes: NodeAreas
    private let plan: SplitPlan
    /// Answers for most ways, which the plan does not name.
    private let plannedWays: IDFilter
    private let isBucketed: Bool

    init(nodes: NodeAreas, plan: SplitPlan, plannedWays: IDFilter, tiles: Int, isBucketed: Bool) {
        self.nodes = nodes
        self.plan = plan
        self.plannedWays = plannedWays
        self.isBucketed = isBucketed
        buckets = TileBuckets(tiles: isBucketed ? tiles : 0)
    }

    mutating func begin(_ block: OSMBlock) {
        buckets.clear()
        singles.removeAll(keepingCapacity: true)
        relations.removeAll(keepingCapacity: true)
    }

    mutating func way(
        id: Int64,
        refs: ArraySlice<Int64>,
        keys: ArraySlice<Int32>,
        values: ArraySlice<Int32>,
        block: OSMBlock
    ) {
        guard let target = target(of: id, refs: refs) else { return }
        guard isBucketed else {
            let way = PBFWriter.Way(id: id, refs: refs.exactly, tags: Self.tags(keys, values, block))
            singles.append((way, target))
            return
        }
        switch target {
        case .one(let tile):
            bucket(id, refs, keys, values, block, to: tile)
        case .set(let set):
            for at in plan.sets.range(of: Int(set)) {
                bucket(id, refs, keys, values, block, to: plan.sets.tiles[at])
            }
        }
    }

    mutating func relation(
        id: Int64,
        memberKinds: ArraySlice<Int32>,
        memberIDs: ArraySlice<Int64>,
        memberRoles: ArraySlice<Int32>,
        keys: ArraySlice<Int32>,
        values: ArraySlice<Int32>,
        block: OSMBlock
    ) {
        guard let set = plan.relationTiles[id] else { return }
        let roles = memberRoles.map { block.text(Int($0)) }
        let members = zip(memberKinds, memberIDs).enumerated().map { at, member in
            PBFWriter.Relation.Member(kind: member.0, ref: member.1, role: at < roles.count ? roles[at] : "")
        }
        let relation = PBFWriter.Relation(id: id, members: members, tags: Self.tags(keys, values, block))
        relations.append((relation, Int(set)))
    }

    /// The plan's tiles, or else the tile of the first node in the map: a way in several is
    /// always planned. Nil for a way beyond the map.
    private func target(of id: Int64, refs: ArraySlice<Int64>) -> WayTarget? {
        if plannedWays.mayContain(id), let set = plan.wayTiles[id] { return .set(set) }
        for ref in refs {
            guard let value = nodes.table.value(for: ref), value != AreaNames.outside else { continue }
            return (AreaNames.isSingle(value) ? value : nodes.names.areas(value).first).map { .one($0) }
        }
        return nil
    }

    /// Never inlined: the reader's loop would grow until the appends are calls.
    @inline(never)
    private mutating func bucket(
        _ id: Int64,
        _ refs: ArraySlice<Int64>,
        _ keys: ArraySlice<Int32>,
        _ values: ArraySlice<Int32>,
        _ block: OSMBlock,
        to tile: UInt16
    ) {
        buckets.add(to: tile, from: block) { run, strings in
            run.ids.append(id)
            run.refs.append(contentsOf: refs)
            run.refEnds.append(Int32(run.refs.count))
            for (key, value) in zip(keys, values) {
                run.tags.append(strings.number(of: key, in: block, among: &run.strings))
                run.tags.append(strings.number(of: value, in: block, among: &run.strings))
            }
        }
    }

    private static func tags(
        _ keys: ArraySlice<Int32>,
        _ values: ArraySlice<Int32>,
        _ block: OSMBlock
    ) -> [(String, String)] {
        zip(keys, values).map { (block.text(Int($0)), block.text(Int($1))) }
    }
}

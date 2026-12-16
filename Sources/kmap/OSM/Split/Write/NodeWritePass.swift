import Foundation

struct NodeWritePass: OSMSink {
    let wantedParts: OSMParts = .nodes
    /// Without the nodes of earlier inputs. Empty where `repeats` is nil.
    private(set) var buckets: TileBuckets<NodeRun>
    /// Where `repeats` is nil: the repeats are still to be dropped.
    private(set) var singles: [(node: PBFNode, target: TileTarget)] = []
    private(set) var spans: [[UInt16]] = []

    private let nodes: NodeAreas
    private let plan: SplitPlan
    private let repeats: NodeRepeats?
    private let places: IDCursor
    private let planned: IDCursor
    /// For `gatherTiles`, between nodes.
    private var spare: [UInt16] = []

    init(nodes: NodeAreas, plan: SplitPlan, tiles: Int, repeats: NodeRepeats?) {
        self.nodes = nodes
        self.plan = plan
        self.repeats = repeats
        places = nodes.table.cursor()
        planned = plan.nodeTiles.cursor()
        buckets = TileBuckets(tiles: repeats != nil ? tiles : 0)
    }

    private var isBucketed: Bool { repeats != nil }

    mutating func begin(_ block: OSMBlock) {
        buckets.clear()
        singles.removeAll(keepingCapacity: true)
        spans.removeAll(keepingCapacity: true)
    }

    mutating func node(id: Int64, lat: Double, lon: Double, tags: ArraySlice<Int32>, block: OSMBlock) {
        if repeats?.isRepeat(id) == true { return }
        let value = places.index(of: id).map { nodes.table.value(at: $0) }
        let extra = planned.index(of: id).map { plan.nodeTiles.set(at: $0) }

        // Most nodes.
        if extra == nil, let value, AreaNames.isSingle(value) {
            if isBucketed {
                bucket(id, lat, lon, tags, block, to: value)
            } else {
                singles.append((Self.node(id, lat, lon, tags, block), .one(value)))
            }
            return
        }
        let tiles = gatherTiles(value: value, extra: extra)
        defer { spare = tiles }
        guard !tiles.isEmpty else { return }
        if isBucketed {
            for tile in tiles { bucket(id, lat, lon, tags, block, to: tile) }
        } else {
            singles.append((Self.node(id, lat, lon, tags, block), .span(Int32(spans.count))))
            spans.append(tiles)
        }
    }

    /// Ascending and once each. In a local: filling a field while the plan is read would retain
    /// the plan's tables every node.
    private mutating func gatherTiles(value: UInt16?, extra: Int?) -> [UInt16] {
        var tiles: [UInt16] = []
        swap(&tiles, &spare)
        tiles.removeAll(keepingCapacity: true)
        if let extra { for at in plan.sets.range(of: extra) { tiles.append(plan.sets.tiles[at]) } }
        if let value {
            if AreaNames.isSingle(value) {
                tiles.append(value)
            } else {
                for place in nodes.names.places(of: value, forShape: false) {
                    tiles.append(nodes.names.area(at: place))
                }
            }
        }
        guard tiles.count > 1 else { return tiles }
        tiles.sort()
        var kept = 1
        for at in 1..<tiles.count where tiles[at] != tiles[kept - 1] {
            tiles[kept] = tiles[at]
            kept += 1
        }
        tiles.removeLast(tiles.count - kept)
        return tiles
    }

    /// Never inlined: the reader's loop would grow until the appends are calls.
    @inline(never)
    private mutating func bucket(
        _ id: Int64,
        _ lat: Double,
        _ lon: Double,
        _ tags: ArraySlice<Int32>,
        _ block: OSMBlock,
        to tile: UInt16
    ) {
        buckets.add(to: tile, from: block) { run, strings in
            var tag = tags.startIndex
            while tag + 1 < tags.endIndex {
                run.tags.append(strings.number(of: tags[tag], in: block, among: &run.strings))
                run.tags.append(strings.number(of: tags[tag + 1], in: block, among: &run.strings))
                tag += 2
            }
            run.append(id, lat, lon)
        }
    }

    private static func node(
        _ id: Int64,
        _ lat: Double,
        _ lon: Double,
        _ tags: ArraySlice<Int32>,
        _ block: OSMBlock
    ) -> PBFNode {
        let pairs = stride(from: tags.startIndex, to: tags.endIndex - 1, by: 2).map {
            (block.text(Int(tags[$0])), block.text(Int(tags[$0 + 1])))
        }
        return PBFNode(id: id, lat: lat, lon: lon, tags: pairs)
    }
}

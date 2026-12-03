import Foundation

struct NodeWritePass: OSMSink {
    let wantedParts: OSMParts = .nodes
    /// For 1 input.
    private(set) var buckets: TileBuckets<PBFWriter.NodeChunk>
    /// For several inputs, where repeats are dropped 1 by 1.
    private(set) var singles: [(node: PBFWriter.Node, target: TileTarget)] = []
    private(set) var spans: [[UInt16]] = []

    private let nodes: NodeAreas
    private let plan: SplitPlan
    private let isBucketed: Bool
    private let cursor: IDTableCursor
    private var planned = 0
    /// For `gatherTiles`, between nodes.
    private var spare: [UInt16] = []

    init(nodes: NodeAreas, plan: SplitPlan, tiles: Int, isBucketed: Bool) {
        self.nodes = nodes
        self.plan = plan
        self.isBucketed = isBucketed
        cursor = IDTableCursor(nodes.table)
        buckets = TileBuckets(tiles: isBucketed ? tiles : 0)
    }

    mutating func begin(_ block: OSMBlock) {
        buckets.clear()
        singles.removeAll(keepingCapacity: true)
        spans.removeAll(keepingCapacity: true)
    }

    mutating func node(id: Int64, lat: Double, lon: Double, tags: ArraySlice<Int32>, block: OSMBlock) {
        let value = cursor.value(for: id)
        // A local: passing `planned` inout would retain the plan's table every node.
        var at = planned
        let extra = plan.nodeTiles.isEmpty ? nil : plan.nodeTiles.set(of: id, walking: &at)
        planned = at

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
            run.ids.append(id)
            run.lats.append(lat)
            run.lons.append(lon)
            var tag = tags.startIndex
            while tag + 1 < tags.endIndex {
                run.tags.append(strings.number(of: tags[tag], in: block, among: &run.strings))
                run.tags.append(strings.number(of: tags[tag + 1], in: block, among: &run.strings))
                tag += 2
            }
        }
    }

    private static func node(
        _ id: Int64,
        _ lat: Double,
        _ lon: Double,
        _ tags: ArraySlice<Int32>,
        _ block: OSMBlock
    ) -> PBFWriter.Node {
        let pairs = stride(from: tags.startIndex, to: tags.endIndex - 1, by: 2).map {
            (block.text(Int(tags[$0])), block.text(Int(tags[$0 + 1])))
        }
        return PBFWriter.Node(id: id, lat: lat, lon: lon, tags: pairs)
    }
}

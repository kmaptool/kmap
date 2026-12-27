import Foundation

/// The barrier nodes of a block, and the nodes of its ways with the kind of each way.
struct BarrierBlock: OSMSink {
    private static let barriers: Set<String> = [
        "gate", "lift_gate", "swing_gate", "kissing_gate", "bollard",
        "block", "cycle_barrier", "stile", "bus_trap", "chain", "gate_lock"
    ]

    private(set) var barriers: [Int64] = []
    private(set) var wayRefs: [Int64] = []
    private(set) var wayKinds: [(refs: Range<Int>, kind: BarrierWayKind)] = []
    private(set) var ferratas = FerrataEndsTally()
    /// The kinds of the ways by their multipolygons.
    private let outlines: [Int64: BarrierWayKind]
    private var outlined: WantedIDs
    private var keys = BlockWords<BarrierWayKey>()

    init(outlines: [Int64: BarrierWayKind] = [:]) {
        self.outlines = outlines
        outlined = WantedIDs(sorted: outlines.keys.sorted())
    }

    mutating func begin(_ block: OSMBlock) {
        keys = BlockWords(BarrierWayKey.names, in: block.strings)
    }

    mutating func node(
        id: Int64,
        lat: Double,
        lon: Double,
        tags: ArraySlice<Int32>,
        block: OSMBlock
    ) {
        var at = tags.startIndex
        while at + 1 < tags.endIndex {
            if keys[tags[at]] == .barrier, Self.barriers.contains(block.text(Int(tags[at + 1]))) {
                barriers.append(id)
                return
            }
            at += 2
        }
    }

    mutating func way(
        id: Int64,
        refs: ArraySlice<Int64>,
        keys: ArraySlice<Int32>,
        values: ArraySlice<Int32>,
        block: OSMBlock
    ) {
        let tags = BarrierWayTags(keys: keys, values: values, kinds: self.keys, in: block)
        ferratas.note(way: id, highway: tags.highway, refs: refs)
        var kind = tags.kind
        if outlined.contains(id), let outline = outlines[id] { kind = max(outline, kind ?? outline) }
        guard let kind else { return }
        let from = wayRefs.count
        wayRefs.append(contentsOf: refs)
        wayKinds.append((from..<wayRefs.count, kind))
    }

    mutating func clear() {
        barriers.removeAll(keepingCapacity: true)
        wayRefs.removeAll(keepingCapacity: true)
        wayKinds.removeAll(keepingCapacity: true)
        ferratas.clear()
    }
}

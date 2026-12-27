import Foundation

struct GroundIndexBuilder: OSMSink {
    /// The map's frame within -180...180, and its far side across 180 deg.
    let frame: BBox
    let farSide: BBox?

    // Node ids arrive ascending: arrays and binary search instead of a dictionary; a file out of
    // order is sorted once.
    var coordIDs: [Int64] = []
    var coordCells: [UInt64] = []
    var ascending = true
    var nodes: [IndexedNode] = []
    var nodesByCell: [UInt64: [Int32]] = [:]
    var ways: [IndexedWay] = []
    var gramPairs: [(gram: UInt64, slot: Int32)] = []
    var relationTags: [Int64: [String: String]] = [:]
    var bareOuterOf: [Int64: Set<Int64>] = [:]
    var bareWays: [Int64: (cells: [UInt64], isClosed: Bool, edited: Int64?)] = [:]
    var relationEdits: [Int64: Int64] = [:]
    /// Of the element that comes next.
    private var edit: Int64?
    /// What the relations of a tagged outer way mean.
    var meaningsAround: [Int64: Set<String>] = [:]
    var inner: Set<Int64> = []
    var outer: Set<Int64> = []

    init(frame: BBox) {
        let sides = frame.sidesOf180
        self.frame = sides[0]
        farSide = sides.count > 1 ? sides[1] : nil
    }

    var wantedParts: OSMParts { .all }
    static var readsEdits: Bool { true }

    mutating func edited(_ seconds: Int64?) { edit = seconds }

    mutating func node(
        id: Int64,
        lat: Double,
        lon: Double,
        tags: ArraySlice<Int32>,
        block: OSMBlock
    ) {
        guard frame.contains(lat: lat, lon: lon) || farSide?.contains(lat: lat, lon: lon) == true else { return }
        let cell = GarminGrid.cell(lat: lat, lon: lon)
        if let last = coordIDs.last, id <= last { ascending = false }
        coordIDs.append(id)
        coordCells.append(cell)
        guard !tags.isEmpty else { return }
        let slot = Int32(nodes.count)
        nodes.append(IndexedNode(id: id, cell: cell, tags: decode(pairs: tags, block), edited: edit))
        nodesByCell[cell, default: []].append(slot)
    }

    mutating func way(
        id: Int64,
        refs: ArraySlice<Int64>,
        keys: ArraySlice<Int32>,
        values: ArraySlice<Int32>,
        block: OSMBlock
    ) {
        if !ascending { sortCoords() }
        var cells: [UInt64] = []
        cells.reserveCapacity(refs.count)
        for ref in refs {
            guard let cell = cell(of: ref) else { continue }
            cells.append(cell)
        }
        guard cells.count >= 2 else { return }
        // By the nodes: the frame may cut some off.
        let isClosed = refs.first == refs.last
        let tags = decode(keys: keys, values: values, block)
        if tags.isEmpty {
            // Kept: a multipolygon may give it meaning.
            bareWays[id] = (cells, isClosed, edit)
            return
        }
        appendWay(IndexedWay(id: id, cells: cells, tags: tags, isClosed: isClosed, edited: edit))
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
        let tags = decode(keys: keys, values: values, block)
        let kind = tags[TagMeaning.relationTypeKey]
        guard kind == GroundIndex.multipolygonType || kind == GroundIndex.boundaryType
        else { return }
        relationTags[id] = tags
        relationEdits[id] = edit
        let meaning = TagMeaning.of(tags)
        let kinds = memberKinds.exactly, ids = memberIDs.exactly, roles = memberRoles.exactly
        // 3 packed fields the decoder does not reconcile: the shortest bounds them.
        for i in 0..<min(kinds.count, ids.count, roles.count) where kinds[i] == 1 {
            let role = block.text(Int(roles[i]))
            if role == GroundIndex.innerRole { inner.insert(ids[i]); continue }
            guard role.isEmpty || role == GroundIndex.outerRole else { continue }
            outer.insert(ids[i])
            if bareWays[ids[i]] != nil {
                bareOuterOf[ids[i], default: []].insert(id)
            } else if let meaning {
                meaningsAround[ids[i], default: []].insert(meaning)
            }
        }
    }

    /// What each way gets from its relations, once all are read.
    mutating func markRings() {
        for at in ways.indices {
            let id = ways[at].id
            ways[at].isInner = inner.contains(id)
            // A piece of the edge of a hole has no side of its own.
            ways[at].isTwofold = ways[at].isInner && !ways[at].isClosed
            ways[at].boundsArea = ways[at].isClosed || outer.contains(id)
            guard let around = meaningsAround[id] else { continue }
            if around != Set([TagMeaning.of(ways[at].tags)].compactMap { $0 }) { ways[at].isTwofold = true }
        }
    }

    mutating func appendWay(_ way: IndexedWay) {
        let slot = Int32(ways.count), cells = way.cells
        ways.append(way)
        for gram in CellGram.grams(of: cells) {
            gramPairs.append((gram, slot))
        }
        if cells.count == 2 { gramPairs.append((CellGram.edge(cells[0], cells[1]), slot)) }
    }

    private func cell(of ref: Int64) -> UInt64? {
        var low = 0, high = coordIDs.count
        while low < high {
            let mid = (low + high) / 2
            if coordIDs[mid] < ref { low = mid + 1 } else { high = mid }
        }
        guard low < coordIDs.count, coordIDs[low] == ref else { return nil }
        return coordCells[low]
    }

    private mutating func sortCoords() {
        let order = coordIDs.indices.sorted { coordIDs[$0] < coordIDs[$1] }
        coordIDs = order.map { coordIDs[$0] }
        coordCells = order.map { coordCells[$0] }
        ascending = true
    }

    private func decode(pairs: ArraySlice<Int32>, _ block: OSMBlock) -> [String: String] {
        var out: [String: String] = [:]
        var i = pairs.startIndex
        while i + 1 < pairs.endIndex {
            out[block.text(Int(pairs[i]))] = block.text(Int(pairs[i + 1]))
            i += 2
        }
        return out
    }

    private func decode(
        keys: ArraySlice<Int32>,
        values: ArraySlice<Int32>,
        _ block: OSMBlock
    ) -> [String: String] {
        var out: [String: String] = [:]
        for (k, v) in zip(keys, values) {
            out[block.text(Int(k))] = block.text(Int(v))
        }
        return out
    }
}

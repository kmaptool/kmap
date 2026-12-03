import Foundation

/// The tiles 1 block's ways touch, and its relations.
struct WayScan: OSMSink {
    /// A triangle and its first node again.
    private static let leastRingRefs = 4

    let wantedParts: OSMParts = [.ways, .relations]
    private(set) var ways: [(id: Int64, target: TileTarget)] = []
    /// Empty for a way beyond the map.
    private(set) var spans: [Set<UInt16>] = []
    /// Without the tiles of their ways, which depend on every block.
    private(set) var relations: [(id: Int64, record: RelationRecord)] = []

    private let nodes: NodeAreas
    /// Placed all at once by `end(_:)`.
    private var held: [(id: Int64, isShape: Bool, refsEnd: Int)] = []
    private var heldRefs: [Int64] = []
    private var found: [Int64] = []

    init(nodes: NodeAreas) {
        self.nodes = nodes
    }

    mutating func clear() {
        ways.removeAll(keepingCapacity: true)
        spans.removeAll(keepingCapacity: true)
        relations.removeAll(keepingCapacity: true)
    }

    mutating func way(
        id: Int64,
        refs: ArraySlice<Int64>,
        keys: ArraySlice<Int32>,
        values: ArraySlice<Int32>,
        block: OSMBlock
    ) {
        let isRing = refs.count >= Self.leastRingRefs && refs.first == refs.last
        heldRefs.append(contentsOf: refs)
        // Drawn but not routed: goes to every tile whose band it is in.
        held.append((id, isRing || Self.isContour(keys, values, block), heldRefs.count))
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
        var record = RelationRecord()
        for (kind, ref) in zip(memberKinds, memberIDs) {
            record.add(ref, kind: OSMMemberKind(rawValue: kind) ?? .relation)
        }
        for node in record.memberNodes {
            if let tiles = nodes.areas(ofNode: node) {
                record.directTiles.formUnion(tiles)
            } else {
                record.hasMissingMember = true
            }
        }
        for (key, value) in zip(keys, values) where block.text(Int(key)) == "type" {
            record.take(type: block.text(Int(value)))
        }
        relations.append((id, record))
    }

    mutating func end(_ block: OSMBlock) {
        guard !held.isEmpty else { return }
        // 1 batch, so the searches wait on memory together.
        if found.count < heldRefs.count { found = [Int64](repeating: 0, count: heldRefs.count) }
        let isBatched = heldRefs.withUnsafeBufferPointer { refs in
            found.withUnsafeMutableBufferPointer { nodes.table.indices(of: refs, into: $0.baseAddress!) }
        }
        var start = 0
        for (id, isShape, end) in held {
            record(id, claims(of: start..<end, isShape: isShape, isBatched: isBatched))
            start = end
        }
        held.removeAll(keepingCapacity: true)
        heldRefs.removeAll(keepingCapacity: true)
    }

    private func claims(of refs: Range<Int>, isShape: Bool, isBatched: Bool) -> TileClaims {
        var claims = TileClaims()
        for at in refs {
            guard let value = isBatched ? batchedValue(at) : nodes.table.value(for: heldRefs[at]) else { continue }
            if value == AreaNames.outside {
                claims.leavesTheMap = true
            } else if AreaNames.isSingle(value) {
                claims.claim(value)
            } else {
                for area in nodes.names.places(of: value, forShape: isShape) {
                    claims.claim(nodes.names.area(at: area))
                }
            }
        }
        return claims
    }

    private func batchedValue(_ at: Int) -> UInt16? {
        found[at] >= 0 ? nodes.table.value(at: Int(found[at])) : nil
    }

    private mutating func record(_ id: Int64, _ claims: TileClaims) {
        if let tile = claims.onlyTile {
            ways.append((id, .one(tile)))
        } else {
            ways.append((id, .span(Int32(spans.count))))
            spans.append(claims.tiles)
        }
    }

    /// By its tag: there is no map type before the style.
    private static func isContour(
        _ keys: ArraySlice<Int32>,
        _ values: ArraySlice<Int32>,
        _ block: OSMBlock
    ) -> Bool {
        for (key, value) in zip(keys, values) where block.text(Int(key)) == "contour" {
            return block.text(Int(value)) == "elevation"
        }
        return false
    }
}

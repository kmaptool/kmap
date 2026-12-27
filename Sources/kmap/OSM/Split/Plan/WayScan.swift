import Foundation

/// The tiles of the ways of a block, and its relations.
struct WayScan: OSMSink {
    /// A triangle and its first node again.
    private static let leastRingRefs = 4

    let wantedParts: OSMParts = [.ways, .relations]
    private(set) var ways: [(id: Int64, extent: WayExtent)] = []
    private(set) var spans: [WaySpan] = []
    /// Without the tiles of their ways, which depend on every block.
    private(set) var relations: [(id: Int64, record: RelationRecord)] = []

    private let nodes: NodeAreas
    /// Placed all at once by `end(_:)`.
    private var held: [(id: Int64, isRing: Bool, isContour: Bool, refsEnd: Int)] = []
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
        held.append((id, isRing, Self.isContour(keys, values, block), heldRefs.count))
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
            record.take(node: nodes.table.value(for: node), named: nodes.names)
        }
        for (key, value) in zip(keys, values) where block.text(Int(key)) == "type" {
            record.take(type: block.text(Int(value)))
        }
        relations.append((id, record))
    }

    mutating func end(_ block: OSMBlock) {
        guard !held.isEmpty else { return }
        // In 1 batch, so that the cache misses overlap.
        if found.count < heldRefs.count { found = [Int64](repeating: 0, count: heldRefs.count) }
        heldRefs.withUnsafeBufferPointer { refs in
            found.withUnsafeMutableBufferPointer { nodes.table.indices(of: refs, into: $0.baseAddress!) }
        }
        var start = 0
        for (id, isRing, isContour, end) in held {
            // Drawn but not routed: goes to every tile whose band it is in.
            let isShape = isRing || isContour, claims = claims(of: start..<end, isShape: isShape)
            if let tile = claims.onlyTile {
                ways.append((id, claims.isNearAnother ? .near(tile) : .one(tile)))
            } else {
                ways.append((id, .span(Int32(spans.count))))
                let span = WaySpan(
                    tiles: claims.tiles,
                    jumps: jumps(of: start..<end),
                    isShape: isShape,
                    isWideRing: isRing && !isContour && claims.sides.isEmpty && !isInABand(start..<end),
                    sides: claims.sides,
                    leavesTheMap: claims.leavesTheMap
                )
                spans.append(span)
            }
            start = end
        }
        held.removeAll(keepingCapacity: true)
        heldRefs.removeAll(keepingCapacity: true)
    }

    private func claims(of refs: Range<Int>, isShape: Bool) -> TileClaims {
        var claims = TileClaims()
        for at in refs {
            guard found[at] >= 0 else { continue }
            let value = nodes.table.value(at: Int(found[at]))
            if let sides = AreaNames.sides(of: value) {
                claims.leave(on: sides)
            } else if AreaNames.isSingle(value) {
                claims.claim(value)
            } else {
                if !isShape, AreaNames.isInABand(value) { claims.isNearAnother = true }
                for area in nodes.names.places(of: value, forShape: isShape) {
                    claims.claim(nodes.names.area(at: area))
                }
            }
        }
        return claims
    }

    /// Whether a tile has all the nodes in its band.
    private func isInABand(_ refs: Range<Int>) -> Bool {
        var common: AreaHits?, last: UInt16?
        for at in refs where found[at] >= 0 {
            let value = nodes.table.value(at: Int(found[at]))
            if value == last { continue }
            last = value
            let areas = nodes.names.shapeAreas(value)
            common = common.map { $0.common(with: areas) } ?? areas
            if common?.count == 0 { return false }
        }
        return true
    }

    private func jumps(of refs: Range<Int>) -> [(from: Int64, to: Int64)] {
        var jumps: [(from: Int64, to: Int64)] = []
        var last: (ref: Int64, value: UInt16)?
        for at in refs where found[at] >= 0 {
            let node = (ref: heldRefs[at], value: nodes.table.value(at: Int(found[at])))
            if let last, !nodes.names.areTogether(last.value, node.value) {
                jumps.append((last.ref, node.ref))
            }
            last = node
        }
        return jumps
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

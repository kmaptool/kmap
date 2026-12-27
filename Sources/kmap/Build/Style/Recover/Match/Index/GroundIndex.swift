import Foundation

/// An OSM extract indexed so a map element can name its way: nodes for coordinates and points,
/// then the tagged ways in the frame as chains of cells, with grams pointing back.
struct GroundIndex {
    static let multipolygonType = "multipolygon"
    static let boundaryType = "boundary"
    static let outerRole = "outer"
    static let innerRole = "inner"

    let grams: GramIndex
    private(set) var ways: [IndexedWay] = []
    private(set) var nodesByCell: [UInt64: [Int32]] = [:]
    private(set) var nodes: [IndexedNode] = []

    init(extract: URL, frame: BBox, stop: StopFlag = StopFlag()) throws {
        var sink = GroundIndexBuilder(frame: frame)
        var reader = PBFReader(url: extract)
        reader.shouldStop = { stop.isRaised }
        try reader.read(into: &sink)
        // The relation lift: a bare outer way takes its relation's tags where its relations mean 1
        // thing. In id order, so the slots are the same every run.
        for wayID in sink.bareOuterOf.keys.sorted() {
            guard let seen = sink.bareOuterOf[wayID],
                let way = sink.bareWays[wayID],
                var tags = Self.lifted(from: seen, in: sink.relationTags)
            else { continue }
            tags[TagMeaning.relationTypeKey] = nil
            let edits = seen.compactMap { sink.relationEdits[$0] } + [way.edited].compactMap { $0 }
            sink.appendWay(
                IndexedWay(id: wayID, cells: way.cells, tags: tags, isClosed: way.isClosed, edited: edits.max())
            )
        }
        sink.markRings()
        ways = sink.ways
        nodes = sink.nodes
        nodesByCell = sink.nodesByCell
        grams = GramIndex(sink.gramPairs)
    }

    /// Tags a bare outer way inherits; nil where its relations disagree. The lowest admin level
    /// wins: mkgmap draws a border as the widest boundary.
    static func lifted(
        from relations: Set<Int64>,
        in tags: [Int64: [String: String]]
    ) -> [String: String]? {
        let held = relations.sorted().compactMap { tags[$0] }
        guard !held.isEmpty,
            Set(held.map { TagMeaning.of($0) }).count == 1
        else { return nil }
        let key = TagMeaning.adminLevelKey
        return held.min { a, b in
            (Int(a[key] ?? "") ?? Int.max) < (Int(b[key] ?? "") ?? Int.max)
        }
    }

    func tags(ofWay slot: Int32) -> [String: String] {
        ways[Int(slot)].tags
    }

    func isTwofold(_ slot: Int32) -> Bool { ways[Int(slot)].isTwofold }

    func isInner(_ slot: Int32) -> Bool { ways[Int(slot)].isInner }
}

import Foundation

/// An OSM extract indexed so a map element can name its way: nodes for coordinates and points,
/// then the tagged ways in the frame as chains of cells, with grams pointing back.
struct GroundIndex {
    static let tooCommonGram = 16

    static let multipolygonType = "multipolygon"
    static let boundaryType = "boundary"
    static let outerRole = "outer"
    static let innerRole = "inner"

    /// (gram, way slot) pairs sorted by gram, for binary search. A gram shared by more than
    /// `tooCommonGram` ways is a grid artefact and is skipped.
    private(set) var gramPairs: [(gram: UInt64, slot: Int32)] = []
    private(set) var ways: [IndexedWay] = []
    private(set) var nodesByCell: [UInt64: [Int32]] = [:]
    private(set) var nodes: [IndexedNode] = []
    /// Inner rings of multipolygons: holes, not things.
    private var inner: Set<Int64> = []

    init(extract: URL, frame: BBox, stop: StopFlag = StopFlag()) throws {
        var sink = GroundIndexBuilder(frame: frame)
        var reader = PBFReader(url: extract)
        reader.shouldStop = { stop.isRaised }
        try reader.read(into: &sink)
        // The relation lift: a bare outer way takes its relation's tags where its relations mean 1
        // thing. In id order, so the slots are the same every run.
        for wayID in sink.bareOuterOf.keys.sorted() {
            guard let seen = sink.bareOuterOf[wayID],
                let cells = sink.bareCells[wayID],
                var tags = Self.lifted(from: seen, in: sink.relationTags)
            else { continue }
            tags[TagMeaning.relationTypeKey] = nil
            sink.appendWay(id: wayID, cells: cells, tags: tags)
        }
        inner = sink.inner
        ways = sink.ways
        nodes = sink.nodes
        nodesByCell = sink.nodesByCell
        var pairs = sink.gramPairs
        pairs.sort { $0.gram < $1.gram }
        gramPairs = pairs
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

    func slots(of gram: UInt64) -> ArraySlice<(gram: UInt64, slot: Int32)> {
        var low = 0, high = gramPairs.count
        while low < high {
            let mid = (low + high) / 2
            if gramPairs[mid].gram < gram { low = mid + 1 } else { high = mid }
        }
        var end = low
        while end < gramPairs.count, gramPairs[end].gram == gram {
            end += 1
            if end - low > Self.tooCommonGram { return gramPairs[low..<low] }
        }
        return gramPairs[low..<end]
    }

    func tags(ofWay slot: Int32) -> [String: String] {
        ways[Int(slot)].tags
    }

    func isInner(_ slot: Int32) -> Bool { inner.contains(ways[Int(slot)].id) }
}

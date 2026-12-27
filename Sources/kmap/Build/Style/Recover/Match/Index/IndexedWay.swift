import Foundation

struct IndexedWay {
    let id: Int64
    let cells: [UInt64]
    let tags: [String: String]
    let isClosed: Bool
    /// Its last edit in seconds since 1970, where the extract has it.
    let edited: Int64?
    /// Whether an area may be drawn from it: a closed way, or a part of a ring.
    var boundsArea: Bool
    /// The inner ring of a multipolygon: a hole, no thing.
    var isInner = false
    /// Whether it bounds an area of a relation that means something else: a river along a wood.
    /// The ring of either is the same. Also a part of the ring of a hole.
    var isTwofold = false

    init(id: Int64, cells: [UInt64], tags: [String: String], isClosed: Bool, edited: Int64? = nil) {
        self.id = id
        self.cells = cells
        self.tags = tags
        self.isClosed = isClosed
        self.edited = edited
        boundsArea = isClosed
    }

    /// All that can be drawn of it. Of a part of a ring the ground is not known.
    func extent(as kind: ElementKind) -> Double {
        kind == .area && cells.first != cells.last ? .infinity : kind.extent(of: cells)
    }
}

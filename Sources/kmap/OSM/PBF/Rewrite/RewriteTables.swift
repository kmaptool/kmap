import Foundation

/// The changes by id. The filters rule out nearly every id before a search.
struct RewriteTables {
    let moves: [Int64: (lat: Double, lon: Double)]
    /// The node that stands for another in the roads.
    let merges: [Int64: Int64]
    let inserts: [Int64: [WayInsert]]
    let barriers: [Int64: String]
    let ferrataEnds: Set<Int64>
    let repeatedVenues: Set<Int64>

    private let nodeFilter: IDFilter
    private let wayFilter: IDFilter
    private let mergeFilter: IDFilter

    init(
        moves: [Int64: (lat: Double, lon: Double)] = [:],
        merges: [Int64: Int64] = [:],
        inserts: [Int64: [WayInsert]] = [:],
        barriers: [Int64: String] = [:],
        ferrataEnds: Set<Int64> = [],
        repeatedVenues: Set<Int64> = []
    ) {
        self.moves = moves
        self.merges = merges
        self.inserts = inserts
        self.barriers = barriers
        self.ferrataEnds = ferrataEnds
        self.repeatedVenues = repeatedVenues
        nodeFilter = IDFilter(Array(moves.keys) + Array(barriers.keys) + Array(ferrataEnds))
        wayFilter = IDFilter(Array(inserts.keys) + Array(repeatedVenues))
        mergeFilter = IDFilter(Array(merges.keys))
    }

    var hasMerges: Bool { !merges.isEmpty }

    @inline(__always)
    func changes(node id: Int64) -> Bool {
        nodeFilter.mayContain(id) && (moves[id] != nil || barriers[id] != nil || ferrataEnds.contains(id))
    }

    @inline(__always)
    func inserts(into way: Int64) -> [WayInsert]? {
        wayFilter.mayContain(way) ? inserts[way] : nil
    }

    @inline(__always)
    func isRepeatedVenue(_ way: Int64) -> Bool {
        wayFilter.mayContain(way) && repeatedVenues.contains(way)
    }

    @inline(__always)
    func merged(_ id: Int64) -> Int64? {
        mergeFilter.mayContain(id) ? merges[id] : nil
    }
}

import Foundation

/// The changes by id. The filters rule out nearly every id before a search.
struct RewriteTables {
    let moves: [Int64: (lat: Double, lon: Double)]
    /// The node that stands for another in the roads.
    let merges: [Int64: Int64]
    /// The ways that are a route by their multipolygon.
    let routeOutlines: Set<Int64>
    let inserts: [Int64: [WayInsert]]
    let barriers: [Int64: BarrierWayKind]
    let ferrataEnds: Set<Int64>
    let repeatedVenues: RepeatedVenues
    /// Of the areas that go, for the places that stay.
    let venueContacts: [VenueKeeper: [VenueContact]]

    private let nodeFilter: IDFilter
    private let wayFilter: IDFilter
    private let mergeFilter: IDFilter

    init(
        moves: [Int64: (lat: Double, lon: Double)] = [:],
        merges: [Int64: Int64] = [:],
        routeOutlines: Set<Int64> = [],
        inserts: [Int64: [WayInsert]] = [:],
        barriers: [Int64: BarrierWayKind] = [:],
        ferrataEnds: Set<Int64> = [],
        repeatedVenues: RepeatedVenues = RepeatedVenues(),
        venueContacts: [VenueKeeper: [VenueContact]] = [:]
    ) {
        self.moves = moves
        self.merges = merges
        self.routeOutlines = routeOutlines
        self.inserts = inserts
        self.barriers = barriers
        self.ferrataEnds = ferrataEnds
        self.repeatedVenues = repeatedVenues
        self.venueContacts = venueContacts
        var nodes = Array(moves.keys) + Array(barriers.keys) + Array(ferrataEnds)
        var ways = Array(inserts.keys) + Array(repeatedVenues.ways)
        for place in venueContacts.keys {
            switch place {
            case .node(let id): nodes.append(id)
            case .area(.way(let id)): ways.append(id)
            case .area(.relation): break
            }
        }
        nodeFilter = IDFilter(nodes)
        wayFilter = IDFilter(ways)
        mergeFilter = IDFilter(Array(merges.keys))
    }

    var hasMerges: Bool { !merges.isEmpty }
    /// Whether a relation may get a tag by its id.
    var hasRelations: Bool {
        !repeatedVenues.relations.isEmpty
            || venueContacts.keys.contains { if case .area(.relation) = $0 { true } else { false } }
    }

    @inline(__always)
    func changes(node id: Int64) -> Bool {
        nodeFilter.mayContain(id) && (moves[id] != nil || barriers[id] != nil || ferrataEnds.contains(id))
    }

    @inline(__always)
    func inserts(into way: Int64) -> [WayInsert]? {
        wayFilter.mayContain(way) ? inserts[way] : nil
    }

    @inline(__always)
    func isRepeatedVenue(way id: Int64) -> Bool {
        wayFilter.mayContain(id) && repeatedVenues.ways.contains(id)
    }

    func isRepeatedVenue(relation id: Int64) -> Bool { repeatedVenues.relations.contains(id) }

    @inline(__always)
    func venueContacts(node id: Int64) -> [VenueContact]? {
        nodeFilter.mayContain(id) ? venueContacts[.node(id)] : nil
    }

    @inline(__always)
    func venueContacts(way id: Int64) -> [VenueContact]? {
        wayFilter.mayContain(id) ? venueContacts[.area(.way(id))] : nil
    }

    func venueContacts(relation id: Int64) -> [VenueContact]? { venueContacts[.area(.relation(id))] }

    @inline(__always)
    func merged(_ id: Int64) -> Int64? {
        mergeFilter.mayContain(id) ? merges[id] : nil
    }
}

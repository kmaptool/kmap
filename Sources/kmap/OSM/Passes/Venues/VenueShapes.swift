import Foundation

/// The areas with a venue tag, of a block or of the whole file, without their places.
struct VenueShapes: OSMSink {
    let wantedParts: OSMParts = [.ways, .relations]

    private(set) var multipolygons: [VenueMultipolygon] = []
    /// Of the ways of this block.
    private(set) var wayIDs: ClosedRange<Int64>?
    /// Of the closed ways.
    var ids: [Int64] = []
    var venues: [Venue] = []
    var contacts: [VenueContact] = []
    /// Way `i` has the nodes `refs[starts[i]..<starts[i + 1]]`.
    var starts: [Int32] = [0]
    var refs: [Int64] = []
    private var words = BlockWords<VenueWord>()

    mutating func begin(_ block: OSMBlock) { words = BlockWords(VenueReader.words, in: block.strings) }

    mutating func way(
        id: Int64,
        refs list: ArraySlice<Int64>,
        keys: ArraySlice<Int32>,
        values: ArraySlice<Int32>,
        block: OSMBlock
    ) {
        wayIDs = wayIDs.map { min($0.lowerBound, id)...max($0.upperBound, id) } ?? id...id
        guard list.count >= RingAssembly.fewestNodes, list.first == list.last else { return }
        let count = min(keys.count, values.count), key = keys.startIndex, value = values.startIndex
        func pair(_ at: Int) -> (key: Int32, value: Int32) { (keys[key + at], values[value + at]) }
        guard let venue = VenueReader.venue(block, words: words, count: count, pair) else { return }
        ids.append(id)
        venues.append(venue)
        contacts.append(VenueContact(block, count: count, pair))
        refs.append(contentsOf: list)
        starts.append(Int32(refs.count))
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
        let count = min(keys.count, values.count), key = keys.startIndex, value = values.startIndex
        func pair(_ at: Int) -> (key: Int32, value: Int32) { (keys[key + at], values[value + at]) }
        guard let venue = VenueReader.venue(block, words: words, count: count, pair),
            MultipolygonMembers.areIn(zip(keys, values), block),
            let members = MultipolygonMembers(kinds: memberKinds, ids: memberIDs, roles: memberRoles, in: block)
        else { return }
        let contact = VenueContact(block, count: count, pair)
        multipolygons.append(VenueMultipolygon(id: id, venue: venue, contact: contact, members: members))
    }

    mutating func absorb(_ part: VenueShapes) {
        multipolygons.append(contentsOf: part.multipolygons)
        ids.append(contentsOf: part.ids)
        venues.append(contentsOf: part.venues)
        contacts.append(contentsOf: part.contacts)
        let base = Int32(refs.count)
        refs.append(contentsOf: part.refs)
        for start in part.starts.dropFirst() { starts.append(base + start) }
    }

    mutating func clear() {
        multipolygons.removeAll(keepingCapacity: true)
        wayIDs = nil
        ids.removeAll(keepingCapacity: true)
        venues.removeAll(keepingCapacity: true)
        contacts.removeAll(keepingCapacity: true)
        starts = [0]
        refs.removeAll(keepingCapacity: true)
    }

    /// - Parameters:
    ///   - rings: of each multipolygon.
    ///   - place: nil for a node past the cut of the extract.
    func areas(
        _ rings: [[[Int64]]],
        at place: (Int64) -> (x: Double, y: Double)?
    ) -> [VenueArea] {
        // mkgmap takes the tags of a multipolygon off its outer ways, so only the relation has a
        // POI.
        var tagsOfOuter: [Int64: Set<String>] = [:]
        let lastOnes = LastCopies.indices(of: multipolygons.map(\.id))
        for i in lastOnes where !rings[i].isEmpty {
            let multipolygon = multipolygons[i], venue = multipolygon.venue
            for way in multipolygon.members.outers {
                tagsOfOuter[way, default: []].formUnion(venue.kinds + venue.features + venue.details)
            }
        }
        let ways = LastCopies.indices(of: ids).compactMap { i -> VenueArea? in
            guard let venue = tagsOfOuter[ids[i]].map(venues[i].without) ?? venues[i] else { return nil }
            let ring = refs[Int(starts[i])..<Int(starts[i + 1])].compactMap(place)
            return VenueArea(id: .way(ids[i]), seen: i, venue: venue, contact: contacts[i], rings: [ring])
        }
        let relations = lastOnes.compactMap { i in
            VenueArea(
                id: .relation(multipolygons[i].id),
                seen: ids.count + i,
                venue: multipolygons[i].venue,
                contact: multipolygons[i].contact,
                rings: rings[i].map { $0.compactMap(place) }
            )
        }
        return ways + relations
    }
}

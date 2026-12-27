import Foundation

/// The objects with a description, of a block or of all the files.
struct GPIScan: OSMSink {
    let rules: PlaceRules

    private(set) var places: [DescribedPlace] = []
    private(set) var areas: [DescribedArea] = []
    private(set) var multipolygons: [DescribedMultipolygon] = []
    private(set) var uninformative = 0
    private(set) var hidden = 0
    /// Of the ways of this block.
    private(set) var wayIDs: ClosedRange<Int64>?
    private var keys = BlockWords<PlaceKeyKind>()

    init(rules: PlaceRules) { self.rules = rules }

    mutating func begin(_ block: OSMBlock) {
        keys = BlockWords(rules.keys, in: block.strings)
    }

    mutating func node(
        id: Int64,
        lat: Double,
        lon: Double,
        tags: ArraySlice<Int32>,
        block: OSMBlock
    ) {
        let at = stride(from: tags.startIndex, to: tags.endIndex - 1, by: 2)
        guard isDescribed(at.lazy.map { tags[$0] }), NodePlaces.isOnEarth(lat: lat, lon: lon),
            let text = text(at.lazy.map { (tags[$0], tags[$0 + 1]) }, block)
        else { return }
        places.append(DescribedPlace(id: .node(id), lat: lat, lon: lon, text: text))
    }

    mutating func way(
        id: Int64,
        refs: ArraySlice<Int64>,
        keys: ArraySlice<Int32>,
        values: ArraySlice<Int32>,
        block: OSMBlock
    ) {
        wayIDs = wayIDs.map { min($0.lowerBound, id)...max($0.upperBound, id) } ?? id...id
        guard refs.count >= RingAssembly.fewestNodes, refs.first == refs.last, isDescribed(keys),
            let text = text(zip(keys, values), block)
        else { return }
        areas.append(DescribedArea(way: id, text: text, refs: Array(refs)))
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
        guard isDescribed(keys), MultipolygonMembers.areIn(zip(keys, values), block),
            let text = text(zip(keys, values), block),
            let members = MultipolygonMembers(kinds: memberKinds, ids: memberIDs, roles: memberRoles, in: block)
        else { return }
        multipolygons.append(DescribedMultipolygon(id: id, text: text, members: members))
    }

    mutating func absorb(_ part: GPIScan) {
        places.append(contentsOf: part.places)
        areas.append(contentsOf: part.areas)
        multipolygons.append(contentsOf: part.multipolygons)
        uninformative += part.uninformative
        hidden += part.hidden
    }

    /// - Requires: the objects of 1 file.
    mutating func keepLastCopies() {
        places = LastCopies.indices(of: places.map(\.id)).map { places[$0] }
        areas = LastCopies.indices(of: areas.map(\.way)).map { areas[$0] }
        multipolygons = LastCopies.indices(of: multipolygons.map(\.id)).map { multipolygons[$0] }
    }

    mutating func clear() { self = GPIScan(rules: rules) }

    /// Whether the keys have both a point of interest and a description. Few objects do, and the
    /// texts are read only for them.
    private func isDescribed(_ keys: some Sequence<Int32>) -> Bool {
        var isInteresting = false, isDescribed = false
        for key in keys {
            switch self.keys[key] {
            case .interest: isInteresting = true
            case .description: isDescribed = true
            case nil: break
            }
        }
        return isInteresting && isDescribed
    }

    private mutating func text(_ tags: some Sequence<(Int32, Int32)>, _ block: OSMBlock) -> PlaceText? {
        var texts: [String: String] = [:]
        for (key, value) in tags { texts[block.text(Int(key))] = block.text(Int(value)) }
        switch rules.answer(texts) {
        case .place(let text): return text
        case .hidden: hidden += 1
        case .uninformative: uninformative += 1
        case .none: break
        }
        return nil
    }
}

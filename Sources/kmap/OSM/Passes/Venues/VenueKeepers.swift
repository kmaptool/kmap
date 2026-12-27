/// The areas that repeat a venue, each with the places for which it goes.
struct VenueKeepers: Equatable {
    private(set) var areas: [VenueID: RepeatedVenue] = [:]

    var repeated: RepeatedVenues { RepeatedVenues(areas.keys) }

    /// By the place that stays, those of the areas that go for it, by their ids. An address is of
    /// all places on the ground, a phone of 1 venue alone.
    var contacts: [VenueKeeper: [VenueContact]] {
        var contacts: [VenueKeeper: [VenueContact]] = [:]
        for (_, area) in areas.filter({ !$0.value.contact.isEmpty }).sorted(by: { $0.key < $1.key }) {
            let places = places(for: area)
            for place in places {
                contacts[place, default: []].append(places.count == 1 ? area.contact : area.contact.withoutPhone)
            }
        }
        return contacts
    }

    /// Of areas that go for each other 1 stays: 2 extracts may have them in different shapes.
    mutating func add(_ id: VenueID, _ repeated: RepeatedVenue) {
        let keepers = repeated.keepers.filter { !reach(of: [$0]).contains(.area(id)) }
        guard !keepers.isEmpty else { return }
        var area = areas[id] ?? RepeatedVenue(contact: repeated.contact)
        area.within.formUnion(repeated.within.intersection(keepers))
        if area.around == nil, let around = repeated.around, keepers.contains(.area(around)) { area.around = around }
        areas[id] = area
    }

    /// Those of another tag, or of another extract with some of the same areas. An extract may have
    /// a part of an area only, and see another one as the outer.
    mutating func join(_ others: VenueKeepers) {
        for (id, other) in others.areas.sorted(by: { $0.key < $1.key }) { add(id, other) }
    }

    /// Those on its ground that stay, or else the 1 place for which it goes at once or by others.
    private func places(for area: RepeatedVenue) -> Set<VenueKeeper> {
        let within = area.within.filter(stays)
        if !within.isEmpty { return within }
        let last = reach(of: area.keepers).filter(stays)
        return last.count == 1 ? last : []
    }

    private func stays(_ place: VenueKeeper) -> Bool {
        if case .area(let id) = place { areas[id] == nil } else { true }
    }

    /// The places, those for which they go themselves, and so on.
    private func reach(of places: Set<VenueKeeper>) -> Set<VenueKeeper> {
        var reach = places, next = Array(places)
        while let place = next.popLast() {
            guard case .area(let id) = place, let area = areas[id] else { continue }
            for keeper in area.keepers where reach.insert(keeper).inserted { next.append(keeper) }
        }
        return reach
    }
}

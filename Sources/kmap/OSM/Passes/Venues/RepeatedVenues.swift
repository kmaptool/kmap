/// The ids of the areas that repeat a venue.
struct RepeatedVenues: Equatable {
    var ways: Set<Int64> = []
    var relations: Set<Int64> = []

    init(_ ids: some Sequence<VenueID> = []) {
        for id in ids {
            switch id {
            case .way(let id): ways.insert(id)
            case .relation(let id): relations.insert(id)
            }
        }
    }
}

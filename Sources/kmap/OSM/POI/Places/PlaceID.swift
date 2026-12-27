/// Nodes, ways and relations have ids of their own.
enum PlaceID: Hashable, Comparable {
    case node(Int64), way(Int64), relation(Int64)

    var isNode: Bool { if case .node = self { true } else { false } }
}

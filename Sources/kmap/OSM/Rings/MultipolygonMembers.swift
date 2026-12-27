/// The ways of a multipolygon.
struct MultipolygonMembers {
    let outers: [Int64]
    let inners: [Int64]

    /// Nil without an outer way.
    init?(kinds: ArraySlice<Int32>, ids: ArraySlice<Int64>, roles: ArraySlice<Int32>, in block: OSMBlock) {
        var outers: [Int64] = [], inners: [Int64] = []
        for (at, (kind, way)) in zip(kinds, ids).enumerated() where kind == OSMMemberKind.way.rawValue {
            // A damaged relation may have fewer roles.
            let role = at < roles.count ? block.text(Int(roles[roles.startIndex + at])) : ""
            if role == "outer" || role.isEmpty { outers.append(way) } else if role == "inner" { inners.append(way) }
        }
        guard !outers.isEmpty else { return nil }
        self.outers = outers
        self.inners = inners
    }

    var ways: [Int64] { outers + inners }

    /// By the type of a relation.
    static func areIn(_ tags: some Sequence<(Int32, Int32)>, _ block: OSMBlock) -> Bool {
        guard let type = tags.first(where: { block.text(Int($0.0)) == "type" }) else { return false }
        return block.text(Int(type.1)) == "multipolygon"
    }

    /// The closed rings. None where the outer ways do not close.
    /// - Parameter refs: the nodes of the ways.
    func rings(from refs: [Int64: [Int64]]) -> (outers: [[Int64]], inners: [[Int64]]) {
        let outers = RingAssembly(joining: outers.compactMap { refs[$0] }).closed
        return outers.isEmpty ? ([], []) : (outers, RingAssembly(joining: inners.compactMap { refs[$0] }).closed)
    }
}

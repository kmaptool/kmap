/// The kinds that the ways of an extract have by their multipolygons, as a fence round a plot. The
/// tags of the ways may not have it.
struct BarrierOutlines: OSMSink {
    let wantedParts: OSMParts = .relations

    /// The strongest kind of each way.
    private(set) var kinds: [Int64: BarrierWayKind] = [:]
    private var keys = BlockWords<BarrierWayKey>()

    mutating func begin(_ block: OSMBlock) { keys = BlockWords(BarrierWayKey.names, in: block.strings) }

    mutating func relation(
        id: Int64,
        memberKinds: ArraySlice<Int32>,
        memberIDs: ArraySlice<Int64>,
        memberRoles: ArraySlice<Int32>,
        keys: ArraySlice<Int32>,
        values: ArraySlice<Int32>,
        block: OSMBlock
    ) {
        let tags = BarrierWayTags(keys: keys, values: values, kinds: self.keys, in: block)
        guard let kind = tags.kind, MultipolygonMembers.areIn(zip(keys, values), block),
            let members = MultipolygonMembers(kinds: memberKinds, ids: memberIDs, roles: memberRoles, in: block)
        else { return }
        for way in members.ways { kinds[way] = max(kind, kinds[way] ?? kind) }
    }

    /// Takes the kinds out of another one, which is empty then.
    mutating func absorb(_ part: inout BarrierOutlines) {
        kinds.merge(part.kinds, uniquingKeysWith: max)
        part.kinds.removeAll(keepingCapacity: true)
    }
}

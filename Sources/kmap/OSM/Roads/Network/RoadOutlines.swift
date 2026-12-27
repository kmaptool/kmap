/// The multipolygons that are obstacles or routes, of a block or of the whole file.
struct RoadOutlines: OSMSink {
    let wantedParts: OSMParts = .relations

    var outlines: [RoadOutline] = []
    private var keys = BlockWords<RoadWayKey>()

    /// Of all the outlines.
    var ways: WantedIDs { WantedIDs(sorted: IDSort.unique(of: outlines.map(\.ways))) }

    /// The outer ways of those that follow the merges.
    var routes: Set<Int64> { Set(outlines.filter(\.followsMerges).flatMap(\.members.outers)) }

    mutating func begin(_ block: OSMBlock) { keys = BlockWords(RoadWayTags.keys, in: block.strings) }

    mutating func relation(
        id: Int64,
        memberKinds: ArraySlice<Int32>,
        memberIDs: ArraySlice<Int64>,
        memberRoles: ArraySlice<Int32>,
        keys: ArraySlice<Int32>,
        values: ArraySlice<Int32>,
        block: OSMBlock
    ) {
        let tags = RoadWayTags(keys: keys, values: values, kinds: self.keys)
        let kind = tags.obstacle(in: block), follows = tags.followsMerges(in: block)
        guard kind != nil || follows, MultipolygonMembers.areIn(zip(keys, values), block),
            let members = MultipolygonMembers(kinds: memberKinds, ids: memberIDs, roles: memberRoles, in: block)
        else { return }
        outlines.append(
            RoadOutline(
                obstacle: kind,
                word: kind.map { tags.word(for: $0, in: block) } ?? "",
                height: tags.height(in: block),
                level: tags.level(in: block),
                followsMerges: follows,
                isRouted: tags.isRouted(in: block),
                members: members
            )
        )
    }
}

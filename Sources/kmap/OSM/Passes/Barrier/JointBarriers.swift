/// The barriers of the regions of a map together. A gate on a border is in 2 extracts, and 1 of
/// them may lack its road. The splitter takes the copy of the first one, so each has the kind of
/// all.
struct JointBarriers {
    private let parts: [BarrierTags]
    /// The strongest kind of the barriers that the extracts do not agree on.
    private var kinds: [Int64: BarrierWayKind] = [:]
    private var ferratas = FerrataEndsTally()

    /// - Parameter parts: by region.
    init(_ parts: [BarrierTags]) {
        self.parts = parts
        guard parts.count > 1 else { return }
        var all: [Int64: BarrierWayKind] = [:]
        for part in parts {
            ferratas.join(part.ferratas)
            all.merge(part.kinds) { first, second in max(first, second) }
        }
        for part in parts {
            for (node, kind) in part.kinds {
                if let strongest = all[node], strongest != kind { kinds[node] = strongest }
            }
        }
    }

    func share(of region: Int) -> BarrierTags {
        guard parts.count > 1 else { return parts[region] }
        var share = parts[region]
        share.ferratas = ferratas
        for (node, kind) in kinds where share.kinds[node] != nil { share.kinds[node] = kind }
        return share
    }
}

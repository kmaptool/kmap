/// The tags that decide the kind of the way a barrier is on.
struct BarrierWayTags {
    private(set) var highway: String?
    private(set) var barrier: String?

    init(
        keys: ArraySlice<Int32>,
        values: ArraySlice<Int32>,
        kinds: BlockWords<BarrierWayKey>,
        in block: OSMBlock
    ) {
        for (i, index) in keys.enumerated() {
            guard i < values.count else { break }
            switch kinds[index] {
            case .highway: highway = block.text(Int(values[values.startIndex + i]))
            case .barrier: barrier = block.text(Int(values[values.startIndex + i]))
            case nil: break
            }
        }
    }

    /// Nil for a way that does not count.
    var kind: BarrierWayKind? { BarrierWayKind.of(highway: highway, barrier: barrier) }
}

/// The levels that a map is drawn in.
struct MapLevels: Sendable {
    /// Those of close up.
    private(set) var closest = ZoomSet()
    private(set) var all = ZoomSet()

    init(closest: ZoomSet = ZoomSet(), others: ZoomSet = ZoomSet()) {
        self.closest = closest
        all = closest
        all.formUnion(others)
    }

    /// The zooms of close up.
    var closeUp: Set<Int> { Set(zooms(of: closest)) }

    /// A level is shown until the next finer one is.
    func zooms(of levels: ZoomSet) -> ZoomSet {
        var out = ZoomSet()
        for level in levels {
            let last = all.next(after: level).map { $0 - 1 } ?? max(level, GarminGrid.fullResolution)
            for zoom in level...last { out.insert(zoom) }
        }
        return out
    }
}

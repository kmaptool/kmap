/// The levels that each number of a map is drawn at, by all its elements.
struct NumberLevels: Sendable {
    private var levels = MapLevels()
    private var sizes = ElementSizes()
    /// The size that half of the elements of a level reach.
    private var middles: [ElementKind: [Int: Int]] = [:]

    init() {}

    init(_ dumps: [ElementDump], levels: MapLevels) {
        self.levels = levels
        for dump in dumps {
            let lanes = Machine.cores, span = (dump.count + lanes - 1) / lanes
            let parts = Lanes.map(lanes, lanes: lanes) { lane in
                var sizes = ElementSizes()
                for at in min(dump.count, lane * span)..<min(dump.count, (lane + 1) * span) {
                    guard let level = dump.resolution(at) else { continue }
                    let element = dump.elements[at]
                    sizes.add(element.kind, element.type, at: level, element.extent(of: dump.chain(at)))
                }
                return sizes
            }
            for part in parts { sizes.add(part) }
        }
        for kind in ElementKind.allCases { middles[kind] = sizes.middles(kind) }
    }

    /// The zooms without the number. A build leaves small elements out further out: only those as large as
    /// half of the elements of a level are missed there, and where none is, the level is as the next finer
    /// one.
    /// - Parameter strays: the share of those drawn at another level that counts as none.
    func empty(_ kind: ElementKind, _ type: Int, strays: Double = 0) -> ZoomSet {
        guard let all = sizes.counts(kind, type) else { return ZoomSet() }
        func isFew(_ counts: [Int: Int], at level: Int) -> Bool {
            guard let most = counts.values.max() else { return false }
            return counts[level].map { Double($0) < strays * Double(most) } ?? true
        }
        var empty: [Int] = [], isEmpty = false
        for level in levels.all.reversed() {
            let least = levels.closest.contains(level) ? 0 : middles[kind]?[level] ?? 0
            let large = sizes.counts(kind, type, from: least) ?? [:]
            if all[level] != nil || !large.isEmpty { isEmpty = isFew(all, at: level) && isFew(large, at: level) }
            if isEmpty { empty.append(level) }
        }
        var zooms = levels.zooms(of: ZoomSet(empty))
        // Further out than all levels the coarsest is shown.
        if let coarsest = levels.all.coarsest, empty.contains(coarsest) {
            for zoom in 0..<coarsest { zooms.insert(zoom) }
        }
        return zooms
    }

    /// The band with the zooms on both sides of it that have the number.
    func widened(_ band: ZoomBand, _ kind: ElementKind, _ type: Int) -> ZoomBand {
        guard let coarsest = levels.all.coarsest, sizes.counts(kind, type) != nil else { return band }
        let empty = empty(kind, type, strays: DeriveThresholds.noise)
        func isDrawn(at zoom: Int) -> Bool { !empty.contains(zoom) && count(kind, type, at: zoom) > 0 }
        var wide = band
        while wide.low > coarsest, isDrawn(at: wide.low - 1) { wide.low -= 1 }
        while wide.high < GarminGrid.fullResolution, isDrawn(at: wide.high + 1) { wide.high += 1 }
        return wide
    }

    /// How many elements of the number are shown at a zoom.
    private func count(_ kind: ElementKind, _ type: Int, at zoom: Int) -> Int {
        guard let level = levels.all.reversed().first(where: { $0 <= zoom }) ?? levels.all.coarsest else { return 0 }
        return sizes.counts(kind, type)?[level] ?? 0
    }
}

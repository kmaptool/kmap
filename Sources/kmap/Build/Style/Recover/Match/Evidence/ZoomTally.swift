/// How many objects were seen, in all, and how much of them at each zoom.
struct ZoomTally: Equatable, Sendable {
    private(set) var count = 0
    /// Empty where the zooms are not known.
    private(set) var zooms: [Int: Int] = [:]
    private(set) var extents: [Int: Double] = [:]

    init(count: Int = 0, zooms: [Int: Int] = [:], extents: [Int: Double] = [:]) {
        self.count = count
        self.zooms = zooms
        self.extents = extents
    }

    func sighting(at zoom: Int) -> Sighting { Sighting(count: zooms[zoom] ?? 0, extent: extents[zoom] ?? 0) }

    mutating func see(at seen: ZoomSet, extent: Double = 0) {
        count += 1
        for zoom in seen {
            zooms[zoom, default: 0] += 1
            extents[zoom, default: 0] += extent
        }
    }

    static func + (one: ZoomTally, other: ZoomTally) -> ZoomTally {
        ZoomTally(
            count: one.count + other.count,
            zooms: one.zooms.merging(other.zooms, uniquingKeysWith: +),
            extents: one.extents.merging(other.extents, uniquingKeysWith: +)
        )
    }
}

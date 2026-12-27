/// The turn that the longitudes of an extract are in, so that near places have near longitudes. For
/// an extract on both sides of 180 deg it begins past the widest empty stretch, and for another it
/// has the extract in the middle.
struct LongitudeCut {
    private static let turn = 360, west = -180

    private let range: Range<Double>

    /// Most extracts are far from 180 deg, which the ends show sooner than the degrees of every
    /// node. The nodes without a place count at the ends: at worst the degrees are read too.
    init(of places: NodePlaces) {
        self.init(ends: Self.ends(of: places.lon), zip(places.lon, places.known).lazy.filter(\.1).map(\.0))
    }

    init(of longitudes: some Sequence<Double>) { self.init(ends: Self.ends(of: longitudes), longitudes) }

    private init(ends: (least: Double, most: Double), _ longitudes: some Sequence<Double>) {
        let isAcross = ends.least < Double(Self.west + 1) && ends.most >= Double(Self.west + Self.turn - 1)
        let start = isAcross ? Self.start(of: longitudes) : (ends.least + ends.most - Double(Self.turn)) / 2
        range = start..<start + Double(Self.turn)
    }

    func placed(_ lon: Double) -> Double {
        lon < range.lowerBound ? lon + Double(Self.turn) : lon >= range.upperBound ? lon - Double(Self.turn) : lon
    }

    private static func ends(of longitudes: some Sequence<Double>) -> (least: Double, most: Double) {
        longitudes.reduce(into: (least: 0.0, most: 0.0)) { ends, lon in
            ends.least = min(ends.least, lon)
            ends.most = max(ends.most, lon)
        }
    }

    private static func start(of longitudes: some Sequence<Double>) -> Double {
        var used = [Bool](repeating: false, count: turn)
        for lon in longitudes { used[min(max(Int(lon.rounded(.down)) - west, 0), turn - 1)] = true }
        guard used[0], used[turn - 1] else { return Double(west) }
        var widest = 0..<0, from = 0
        for degree in used.indices where used[degree] {
            if degree - from > widest.count { widest = from..<degree }
            from = degree + 1
        }
        return Double(widest.upperBound + west)
    }
}

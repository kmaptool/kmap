/// The grid of a raster in whole thousandths of an arc-second, counted from the equator and the
/// prime meridian. Copernicus steps by 1.5 arc-seconds of longitude past 50 deg.
struct ArcLattice {
    static let perArcSecond = 1000
    static let perDegree = HGTGrid.arcSecondsPerDegree * perArcSecond
    static let perTurn = 360 * perDegree
    /// How far a figure in degrees may be from the lattice and still be on it.
    private static let tolerance = 1e-3

    private(set) var originLon: Int
    let originLat: Int
    let stepLon: Int
    /// Southwards.
    let stepLat: Int

    /// Nil for a raster off the lattice.
    init?(_ placement: GeoTIFFPlacement) {
        guard let stepLon = Self.whole(placement.stepLon), stepLon >= 1,
            let stepLat = Self.whole(-placement.stepLat), stepLat >= 1,
            let originLon = Self.whole(placement.originLon), let originLat = Self.whole(placement.originLat)
        else { return nil }
        self.originLon = originLon
        self.originLat = originLat
        self.stepLon = stepLon
        self.stepLat = stepLat
    }

    /// By whole turns, so that the first sample is the last one no more than a step inside the west
    /// edge of the cell. The same place may be written as 180 and as -180, and a raster of the
    /// globe begins far to the west.
    func turned(to cell: DegreeCell) -> ArcLattice {
        let last = cell.lon * Self.perDegree + stepLon
        var turned = self
        turned.originLon = last - Self.remainder(last - originLon, Self.perTurn)
        return turned
    }

    /// Whether the samples of `next` go on after `columns` samples of this one, on the same rows.
    func goes(on next: ArcLattice, after columns: Int) -> Bool {
        stepLon == next.stepLon && stepLat == next.stepLat && originLat == next.originLat
            && (next.originLon - originLon - columns * stepLon) % Self.perTurn == 0
    }

    /// Rounded down.
    static func quotient(_ a: Int, _ b: Int) -> Int {
        let q = a / b
        return a % b != 0 && (a < 0) != (b < 0) ? q - 1 : q
    }

    /// From 0 to `b`, also below 0.
    static func remainder(_ a: Int, _ b: Int) -> Int { a - quotient(a, b) * b }

    private static func whole(_ degrees: Double) -> Int? {
        let units = (degrees * Double(perDegree)).rounded()
        guard abs(degrees * Double(perDegree) - units) < tolerance else { return nil }
        return Int(exactly: units)
    }
}

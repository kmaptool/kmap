import Foundation

/// Map units of interest, cut to a region's outline where known.
struct ImgGround {
    let minLat: Int32, minLon: Int32, maxLat: Int32, maxLon: Int32
    /// The region whose extract this is: a header's box holds ground the extract has no data on.
    let outline: kmap.Region?

    /// From degrees, with 1 unit of slack so a vertex on the edge is kept.
    init(_ box: BBox, outline: kmap.Region? = nil) {
        let units = GarminGrid.unitsPerDegree
        minLat = Int32((box.minLat * units).rounded(.down)) - 1
        minLon = Int32((box.minLon * units).rounded(.down)) - 1
        maxLat = Int32((box.maxLat * units).rounded(.up)) + 1
        maxLon = Int32((box.maxLon * units).rounded(.up)) + 1
        self.outline = outline
    }

    func contains(_ c: ImgCoord) -> Bool {
        if holds(lat: c.lat, lon: c.lon) { return true }
        // An element east of 180 deg runs past the end of the scale.
        let half = GarminGrid.turn / 2
        if c.lon >= half { return holds(lat: c.lat, lon: c.lon - GarminGrid.turn) }
        if c.lon <= -half { return holds(lat: c.lat, lon: c.lon + GarminGrid.turn) }
        return false
    }

    /// What the outline says of a whole subdivision: all on the ground, none, or nil where each
    /// element is asked. Across 180 deg, side by side.
    func holds(_ division: ImgSubdivision) -> Bool? {
        guard let outline else { return nil }
        let sides = division.box.sidesOf180.map { outline.holdsWhole($0) }
        if sides.allSatisfy({ $0 == true }) { return true }
        return sides.allSatisfy({ $0 == false }) ? false : nil
    }

    private func holds(lat: Int32, lon: Int32) -> Bool {
        guard lat >= minLat, lat <= maxLat, lon >= minLon, lon <= maxLon else { return false }
        guard let outline else { return true }
        return outline.holds(lat: Double(lat) * GarminGrid.degreesPerUnit, lon: Double(lon) * GarminGrid.degreesPerUnit)
    }
}

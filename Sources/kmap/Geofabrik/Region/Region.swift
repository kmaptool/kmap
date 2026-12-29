import Foundation

/// An extract in the index of Geofabrik.
struct Region {
    /// A ring with fewer points has no area.
    private static let leastRing = 3

    let id: String
    let name: String
    let parentID: String?
    let pbfURL: URL?
    /// Around all of the region.
    let bbox: BBox
    /// A box per ring of the outline, so a region across 180 deg has 2 distant boxes and not 1
    /// round the globe. For counting ground, as elevation cells.
    let boxes: [BBox]
    /// The outline, a ring per entry of `boxes`.
    var rings: [RegionRing] = []
    var childIDs: [String] = []

    var hasChildren: Bool { !childIDs.isEmpty }

    /// The DEM tiles of 1 x 1 deg in its boxes. One in several boxes is counted once.
    var demTileCount: Int { ElevationFootprint.cellCount(of: boxes) }

    var md5URL: URL? { pbfURL.flatMap(ExtractNames.checksum) }

    /// The area of the outline without its enclaves. Only to compare regions.
    var outlineArea: Double {
        guard !rings.isEmpty else { return (boxes.isEmpty ? [bbox] : boxes).map(EqualArea.area).reduce(0, +) }
        let solid = rings.filter { $0.points.count >= Self.leastRing }
        return solid.indices.reduce(0.0) { sum, at in
            let around = solid.indices.filter { $0 != at && solid[at].isInside(solid[$0]) }.count
            return sum + (around.isMultiple(of: 2) ? solid[at].area : -solid[at].area)
        }
    }

    /// Even-odd over all the rings, so an enclave is left out. A region without an outline goes by
    /// its boxes.
    func holds(lat: Double, lon: Double) -> Bool {
        guard !rings.isEmpty else {
            return (boxes.isEmpty ? [bbox] : boxes).contains { $0.contains(lat: lat, lon: lon) }
        }
        var inside = false
        for at in rings.indices where rings[at].points.count >= Self.leastRing {
            if at < boxes.count, !boxes[at].contains(lat: lat, lon: lon) { continue }
            if rings[at].holds(lat: lat, lon: lon) { inside.toggle() }
        }
        return inside
    }

    /// Whether the whole box is inside the outline or outside it. Nil where the outline crosses the
    /// box, or may.
    func holdsWhole(_ box: BBox) -> Bool? {
        guard !rings.isEmpty else { return nil }
        for at in rings.indices where rings[at].points.count >= Self.leastRing {
            if at < boxes.count, !boxes[at].intersects(box) { continue }
            if rings[at].mayCross(box) { return nil }
        }
        return holds(lat: (box.minLat + box.maxLat) / 2, lon: (box.minLon + box.maxLon) / 2)
    }
}

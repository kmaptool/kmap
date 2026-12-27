import Foundation

/// The ground of a region. Elevation comes by the degree, and what is past the outline has no data
/// of the region.
struct RegionOutline {
    /// Geofabrik names the outline after the extract. Another address has none.
    private static let extractSuffix = "-latest.osm.pbf", polySuffix = ".poly"

    /// From -180 to 180.
    let rings: [OutlineRing]

    init(rings: [OutlineRing]) { self.rings = rings.flatMap { $0.sides() } }

    /// Without the holes.
    var grounds: [OutlineRing] { rings.filter { !$0.isHole } }

    /// The polygon the extract was cut with, from the cache or from Geofabrik.
    /// Nil where Geofabrik has none that reads.
    static func of(_ region: Region) async throws -> RegionOutline? {
        Paths.ensure(Paths.polyCache)
        let file = Paths.polyCache.appendingPathComponent(FileTools.slugify(region.id) + polySuffix)
        if let text = try? String(contentsOf: file, encoding: .utf8), let outline = PolyFile.outline(text) {
            return outline
        }
        guard let extract = region.pbfURL?.absoluteString, extract.hasSuffix(extractSuffix),
            let url = URL(string: extract.dropLast(extractSuffix.count) + polySuffix)
        else { return nil }
        let data = try await Fetch.briefly(url)
        guard let text = String(data: data, encoding: .utf8), let outline = PolyFile.outline(text) else { return nil }
        try? FileTools.write(data, to: file)
        return outline
    }

    /// - Parameter lon: may be past 180 deg.
    func contains(lat: Double, lon: Double) -> Bool {
        [lon, lon - 360, lon + 360].contains { lon in
            let holding = rings.filter { $0.contains((lon, lat)) }
            return !holding.isEmpty && !holding.contains(where: \.isHole)
        }
    }
}

import Foundation

/// Puts the areas of a scan on the ground: the places of their nodes, and the ways of
/// multipolygons, which come before their relations in a file.
struct PlaceFinder {
    let scan: GPIScan
    let urls: [URL]
    /// By file.
    let wayBlocks: [WayBlocks]
    let shouldStop: () -> Bool

    /// The points of the nodes, then those of the areas.
    func places() throws -> [DescribedPlace] {
        guard !scan.areas.isEmpty || !scan.multipolygons.isEmpty else { return scan.places }
        let rings = try self.rings()
        let refs = rings.flatMap { Array($0.outers.joined()) + Array($0.inners.joined()) }
        let wanted = IDSort.unique(of: [scan.areas.flatMap(\.refs), refs])
        let gathered = try urls.map {
            try NodePlacesReader(reader: PBFReader(url: $0, shouldStop: shouldStop)).places(of: wanted)
        }
        func ring(_ refs: [Int64]) -> [RingInterior.Place] {
            refs.compactMap { id in gathered.firstResult { $0.place(of: id) } }
        }

        /// Of the largest outer ring without the holes, so that no point is in a courtyard.
        func interior(of outers: [[Int64]], holes: [[Int64]] = []) -> RingInterior.Place? {
            let loops = outers.flatMap(RingAssembly.loops)
            let sizes = (loops.isEmpty ? outers : loops).map(ring).map { (ring: $0, area: RingInterior.area($0)) }
                .sorted { $0.area > $1.area }
            // A courtyard may touch the ring around it, as another loop of 1 way.
            return sizes.first.flatMap {
                RingInterior.point($0.ring, holes: sizes.dropFirst().map(\.ring) + holes.map(ring))
            }
        }

        var polygons: [DescribedPlace] = []
        /// By the id of an outer way.
        var textsOfOuter: [Int64: [PlaceText]] = [:]
        for (multipolygon, rings) in zip(scan.multipolygons, rings) {
            guard let inside = interior(of: rings.outers, holes: rings.inners) else { continue }
            polygons.append(
                DescribedPlace(
                    id: .relation(multipolygon.id),
                    lat: inside.lat,
                    lon: inside.lon,
                    text: multipolygon.text
                )
            )
            for way in multipolygon.members.outers { textsOfOuter[way, default: []].append(multipolygon.text) }
        }
        let areas = scan.areas.compactMap { area -> DescribedPlace? in
            // An outer way with the tags of its multipolygon has 1 point with it. Its own one might
            // be in the courtyard.
            guard textsOfOuter[area.way]?.contains(area.text) != true, let inside = interior(of: [area.refs])
            else { return nil }
            return DescribedPlace(id: .way(area.way), lat: inside.lat, lon: inside.lon, text: area.text)
        }
        return scan.places + areas + polygons
    }

    /// Of each multipolygon.
    private func rings() throws -> [(outers: [[Int64]], inners: [[Int64]])] {
        guard !scan.multipolygons.isEmpty else { return [] }
        let wanted = IDSort.unique(of: scan.multipolygons.map(\.members.ways))
        var refs: [Int64: [Int64]] = [:]
        for (url, blocks) in zip(urls, wayBlocks) {
            let found = try blocks.refs(of: wanted, by: PBFReader(url: url, shouldStop: shouldStop))
            refs.merge(found) { first, _ in first }
        }
        return scan.multipolygons.map { $0.members.rings(from: refs) }
    }
}

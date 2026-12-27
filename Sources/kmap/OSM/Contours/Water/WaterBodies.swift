import Foundation

/// The water of extracts, where the contours end. The surface of a lake is level, and the elevation
/// does not have the shores of OSM. A device draws every line over every polygon, so the lines are
/// cut here.
struct WaterBodies: Sendable {
    private struct Degree: Hashable, Sendable {
        let lat: Int32, lon: Int32
    }

    private(set) var rings: [WaterRing] = []
    /// The rings of each degree, by its south-west corner, and how far east of their own longitudes
    /// it has them: a whole turn over 180 deg, or 0.
    private var byDegree: [Degree: [(ring: Int32, east: Int32)]] = [:]

    var isEmpty: Bool { rings.isEmpty }

    /// Those with a part in the degree of this south-west corner, or in the row or column of the
    /// next one that `WaterCells` has.
    func rings(in lat: Int, _ lon: Int) -> [WaterRing] {
        (byDegree[Degree(lat: Int32(lat), lon: Int32(lon))] ?? []).map { rings[Int($0.ring)].moved(east: Int($0.east)) }
    }

    mutating func add(_ ring: WaterRing) {
        guard ring.count >= RingAssembly.fewestNodes else { return }
        let ring = ring.continued
        let box = ring.box
        let index = Int32(rings.count)
        rings.append(ring)
        let cell = 1 / Double(WaterCells.perDegree)
        for lat in Int((box.minLat - cell).rounded(.down))...Int(box.maxLat.rounded(.down)) {
            for lon in Int((box.minLon - cell).rounded(.down))...Int(box.maxLon.rounded(.down)) {
                let east = lon < -180 ? 360 : lon >= 180 ? -360 : 0
                byDegree[Degree(lat: Int32(lat), lon: Int32(lon + east)), default: []].append((index, Int32(east)))
            }
        }
    }

    mutating func add(contentsOf other: WaterBodies) { for ring in other.rings { add(ring) } }
}

/// The rings of a multipolygon as shores and islands. An island may have no role, or a wrong one,
/// so a ring in the water of a shore is an island.
struct WaterNesting {
    private struct Ring {
        let nodes: [Int64], area: Double
        var isShore: Bool
        let water: WaterRing, box: BBox
    }

    private(set) var shores: [[Int64]] = []
    /// The islands that the roles do not name.
    private(set) var unnamed: [[Int64]] = []

    /// - Parameters:
    ///   - rings: those that are no islands by their roles.
    ///   - ring: with the places of the nodes.
    init(rings: [[Int64]], islands: [[Int64]], ring: ([Int64]) -> WaterRing) {
        guard rings.count > 1 else {
            shores = rings
            return
        }
        func placed(_ nodes: [[Int64]], areShores: Bool) -> [Ring] {
            nodes.map {
                let water = ring($0).continued
                return Ring(nodes: $0, area: water.area, isShore: areShores, water: water, box: water.box)
            }
        }
        var larger: [Ring] = []
        let all = placed(rings, areShores: true) + placed(islands, areShores: false)
        for var ring in all.sorted(by: { $0.area == $1.area ? $0.isShore && !$1.isShore : $0.area > $1.area }) {
            if ring.isShore {
                ring.isShore = !Self.isInWater(ring.water, of: larger)
                if ring.isShore { shores.append(ring.nodes) } else { unnamed.append(ring.nodes) }
            }
            larger.append(ring)
        }
    }

    /// By the smallest of the larger rings that has it.
    private static func isInWater(_ ring: WaterRing, of larger: [Ring]) -> Bool {
        let places = (0..<ring.count).map { (lat: ring.lat($0), lon: ring.lon($0)) }
        guard let place = RingInterior.point(places) else { return false }
        // A ring across 180 deg goes on past it.
        let lons = [place.lon, place.lon - 360, place.lon + 360]
        let around = larger.last { ring in
            lons.contains {
                ring.box.contains(lat: place.lat, lon: $0) && ring.water.contains(lat: place.lat, lon: $0)
            }
        }
        return around?.isShore ?? false
    }
}

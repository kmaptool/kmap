import Foundation

/// The water of a degree as cells, so that a point of a contour is looked up, however many lakes
/// there are, and the lines cut at the shores.
struct WaterMask: ContourGround {
    /// Metres of 2 cells. A shorter piece between 2 shores is a notch in a shore.
    static let shortestBetweenShores = 2 * GroundMetres.perDegree / Double(WaterCells.perDegree)

    /// Of a segment over a shore: from 15 m to a quarter of a metre.
    private static let halvings = 6

    let cell = 1 / Double(WaterCells.perDegree)
    private var cells: WaterCells

    /// Nil for a degree without water.
    init?(cellAt lat: Int, _ lon: Int, water: WaterBodies) {
        let rings = water.rings(in: lat, lon)
        guard !rings.isEmpty else { return nil }
        cells = WaterCells(lat: lat, lon: lon)
        var lakes: [Int64: [(ring: WaterRing, isIsland: Bool)]] = [:], ponds: [WaterRing] = []
        var cut: [(ring: WaterRing, relation: Int64)] = []
        for ring in rings {
            switch ring.part {
            case .pond: ponds.append(ring)
            case .shore(let relation): lakes[relation, default: []].append((ring, false))
            case .island(let relation): lakes[relation, default: []].append((ring, true))
            case .cutIsland(let relation): cut.append((ring, relation))
            }
        }
        // Another extract may have the whole of an island.
        for (ring, relation) in cut
        where !(lakes[relation] ?? []).contains(where: { $0.isIsland && $0.ring.hasPoints(of: ring) }) {
            lakes[relation, default: []].append((ring, true))
        }
        for rings in lakes.values {
            guard rings.contains(where: \.isIsland) else {
                for (ring, _) in rings { cells.fill(ring, wet: true) }
                continue
            }
            // An island is in the water of its own multipolygon only: a lake mapped on another
            // one's island stays.
            var layer = cells.layer(under: rings.map(\.ring))
            for (ring, isIsland) in Self.outermostFirst(rings) { layer.fill(ring, wet: !isIsland) }
            cells.formUnion(layer)
        }
        // Last, as a pond may be on an island.
        for ring in ponds { cells.fill(ring, wet: true) }
    }

    func isWater(lat: Double, lon: Double) -> Bool { cells.isWet(lat: lat, lon: lon) }

    func keeps(lat: Double, lon: Double) -> Bool { !isWater(lat: lat, lon: lon) }

    /// The lines without their parts over water, each up to the shore.
    func clip(_ lines: [ContourLine]) -> [ContourLine] {
        ContourClip(ground: self, halvings: Self.halvings, shortest: Self.shortestBetweenShores).clip(lines)
    }

    /// A lake may be on an island of its own multipolygon.
    private static func outermostFirst(
        _ rings: [(ring: WaterRing, isIsland: Bool)]
    ) -> [(ring: WaterRing, isIsland: Bool)] {
        let sized = rings.map { (ring: $0.ring, isIsland: $0.isIsland, area: $0.ring.area) }
        return sized.sorted { $0.area == $1.area ? !$0.isIsland && $1.isIsland : $0.area > $1.area }
            .map { ($0.ring, $0.isIsland) }
    }
}

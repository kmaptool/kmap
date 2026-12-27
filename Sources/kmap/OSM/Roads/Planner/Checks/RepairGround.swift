import Foundation

/// Whether the ground between the lines is too steep for a join.
struct RepairGround {
    /// Metres. The elevation is too coarse for a smaller gap.
    private static let leastGap = 2.0
    /// Metres that one end may be above the other, and that the ground may sink between them.
    private static let step = 8.0
    private static let dip = 6.0
    private static let cliffDegrees = 50.0

    let terrain: Terrain

    /// Nil where the ground allows a join.
    func between(
        _ p: (lat: Double, lon: Double),
        _ q: (lat: Double, lon: Double),
        metres: Double
    ) -> RepairBlockage? {
        guard metres > Self.leastGap,
            let here = terrain.elevation(p.lat, p.lon), let there = terrain.elevation(q.lat, q.lon)
        else { return nil }
        let drop = abs(here - there)
        if drop > Self.step { return RepairBlockage(kind: .cliff, word: "drop", height: Float(drop)) }
        if let middle = terrain.elevation((p.lat + q.lat) / 2, (p.lon + q.lon) / 2),
            min(here, there) - middle > Self.dip
        {
            return RepairBlockage(kind: .ravine, word: "ravine", height: Float(min(here, there) - middle))
        }
        if let steep = terrain.slope(p.lat, p.lon), steep > Self.cliffDegrees {
            return RepairBlockage(kind: .cliff, word: "face", height: .nan)
        }
        return nil
    }
}

import Foundation

struct ImgCoord {
    let lat: Int32
    let lon: Int32

    /// An element wholly past 180 deg, as a tile across it draws, is brought back to the ground's
    /// side; an element across 180 deg stays whole.
    static func broughtRound(_ coords: [ImgCoord]) -> [ImgCoord] {
        let half = GarminGrid.turn / 2
        guard let first = coords.first, first.lon >= half || first.lon <= -half else { return coords }
        let east = first.lon > 0
        guard coords.allSatisfy({ east ? $0.lon >= half : $0.lon <= -half }),
            coords.contains(where: { east ? $0.lon > half : $0.lon < -half })
        else { return coords }
        return coords.map { ImgCoord(lat: $0.lat, lon: east ? $0.lon - GarminGrid.turn : $0.lon + GarminGrid.turn) }
    }
}

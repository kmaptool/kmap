import Foundation

struct DescribedPlace {
    private struct Spot: Hashable {
        let lat: UInt64, lon: UInt64
        let text: PlaceText
    }

    let id: PlaceID
    var lat: Double
    var lon: Double
    var text: PlaceText

    /// Without the copies: extracts overlap at their borders, and may be of different days. Nor an
    /// object mapped twice in 1 place.
    static func unique(_ places: [DescribedPlace]) -> [DescribedPlace] {
        var ids = Set<PlaceID>(), spots = Set<Spot>()
        return places.filter {
            ids.insert($0.id).inserted
                && spots.insert(Spot(lat: $0.lat.bitPattern, lon: $0.lon.bitPattern, text: $0.text)).inserted
        }
    }
}

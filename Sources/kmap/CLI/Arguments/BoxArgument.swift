import Foundation

/// A box in degrees, `S,W,N,E`. Across the 180th meridian the east is past 180: `-20,176,-12,183`.
enum BoxArgument {
    static func of(_ text: String) -> BBox? {
        let parts = text.split(separator: ",", omittingEmptySubsequences: false)
            .map { Double($0.trimmingCharacters(in: .whitespaces)) }
        guard parts.count == 4, let south = parts[0], let west = parts[1], let north = parts[2], let east = parts[3],
            -90 <= south, south < north, north <= 90,
            -180 <= west, west < east, west <= 180, east <= west + 360
        else { return nil }
        // A whole turn is the world, wherever it starts.
        if east == west + 360 { return BBox(minLon: -180, minLat: south, maxLon: 180, maxLat: north) }
        return BBox(minLon: west, minLat: south, maxLon: east, maxLat: north)
    }
}

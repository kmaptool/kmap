import Foundation

/// The areas of an `areas.list`, the splitter's own format: `63410001: lat,lon to lat,lon`.
enum SplitAreas {
    /// Throws on an unreadable line: a missing area is a hole in the map.
    static func of(_ text: String) throws -> [TileArea] {
        try TextLines.of(text).enumerated().compactMap { index, line in
            let row = line.trimmingCharacters(in: .whitespaces)
            guard !row.isEmpty, !row.hasPrefix("#") else { return nil }
            guard let area = area(row) else { throw SplitAreasTrouble(line: index + 1, text: row) }
            return area
        }
    }

    private static func area(_ row: String) -> TileArea? {
        guard let colon = row.firstIndex(of: ":") else { return nil }
        let corners = row[row.index(after: colon)...].components(separatedBy: " to ").map(corner)
        guard corners.count == 2, let low = corners[0], let high = corners[1] else { return nil }
        return TileArea(minLat: low.lat, minLon: low.lon, maxLat: high.lat, maxLon: high.lon)
    }

    private static func corner(_ text: String) -> (lat: Int32, lon: Int32)? {
        let parts = text.split(separator: ",", omittingEmptySubsequences: false)
            .map { Int32($0.trimmingCharacters(in: .whitespaces)) }
        guard parts.count == 2, let lat = parts[0], let lon = parts[1] else { return nil }
        return (lat, lon)
    }
}

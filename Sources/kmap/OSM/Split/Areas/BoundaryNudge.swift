import Foundation

/// Moves tile boundaries off very round coordinates, where a receiver draws a line.
enum BoundaryNudge {
    private static let tooRoundStride: Int32 = 1 << 16

    /// Only boundaries 2 areas share move, so no ground is lost.
    static func offPowersOfTwo(_ areas: [TileArea]) -> [TileArea] {
        guard areas.count > 1 else { return areas }
        let lats = steps(areas, { ($0.minLat, $0.maxLat) }, across: { ($0.minLon, $0.maxLon) })
        let lons = steps(areas, { ($0.minLon, $0.maxLon) }, across: { ($0.minLat, $0.maxLat) })
        guard !lats.isEmpty || !lons.isEmpty else { return areas }

        func moved(_ value: Int32, _ step: [Int32: Int32]) -> Int32 { value + (step[value] ?? 0) }
        return areas.map {
            TileArea(
                minLat: moved($0.minLat, lats),
                minLon: moved($0.minLon, lons),
                maxLat: moved($0.maxLat, lats),
                maxLon: moved($0.maxLon, lons)
            )
        }
    }

    /// A cell up, or down where up is not safe, or not at all.
    private static func steps(
        _ areas: [TileArea],
        _ pick: (TileArea) -> (Int32, Int32),
        across: (TileArea) -> (Int32, Int32)
    ) -> [Int32: Int32] {
        let lows = Set(areas.map { pick($0).0 }), highs = Set(areas.map { pick($0).1 })
        var out: [Int32: Int32] = [:]
        for value in lows.intersection(highs) where value != 0 && value % tooRoundStride == 0 {
            let starting = areas.filter { pick($0).0 == value }
            let ending = areas.filter { pick($0).1 == value }
            // An area 1 cell deep would be left with no ground.
            if starting.allSatisfy({ pick($0).1 - value > MapUnits.grain }),
                covers(ending.map(across), starting.map(across))
            {
                out[value] = MapUnits.grain
            } else if ending.allSatisfy({ value - pick($0).0 > MapUnits.grain }),
                covers(starting.map(across), ending.map(across))
            {
                out[value] = -MapUnits.grain
            }
        }
        return out
    }

    /// The row a move gives away must have an area to take it.
    private static func covers(_ cover: [(Int32, Int32)], _ spans: [(Int32, Int32)]) -> Bool {
        let sorted = cover.sorted { $0.0 < $1.0 }
        return spans.allSatisfy { from, to in
            var reach = from
            for span in sorted where span.0 <= reach { reach = max(reach, span.1) }
            return reach >= to
        }
    }
}

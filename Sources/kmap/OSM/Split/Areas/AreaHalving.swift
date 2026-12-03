import Foundation

enum AreaHalving {
    static func halve(_ areas: [TileArea], at chosen: Set<Int>) -> [TileArea] {
        areas.enumerated().flatMap { index, area in chosen.contains(index) ? halves(of: area) : [area] }
    }

    /// Cut on the grid along the longer side; whole where it is 1 cell wide.
    private static func halves(of area: TileArea) -> [TileArea] {
        let tall = (area.maxLat - area.minLat) >= (area.maxLon - area.minLon)
        let low = tall ? area.minLat : area.minLon
        let high = tall ? area.maxLat : area.maxLon
        let cut = ((low + (high - low) / 2) >> MapUnits.gridShift) << MapUnits.gridShift
        guard cut > low, cut < high else { return [area] }
        var lower = area, upper = area
        if tall {
            lower.maxLat = cut
            upper.minLat = cut
        } else {
            lower.maxLon = cut
            upper.minLon = cut
        }
        return [lower, upper]
    }
}

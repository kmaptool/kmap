import Foundation

/// Which areas a point is in, by a grid of cells.
struct AreaLookup {
    static let none = UInt16.max

    private let areas: [TileArea]
    private let shapeOverlap: Int32
    /// Round all of them and their bands.
    private let bounds: TileArea
    private let box: GridRect
    private let rows: Int
    private let columns: Int
    private let grid: [UInt16]
    /// Whether a cell and the 8 round it are all in 1 area.
    private let plain: [Bool]

    init(areas: [TileArea], shapeOverlap: Int32 = TileOverlap.shape) {
        self.areas = areas
        self.shapeOverlap = shapeOverlap
        bounds = areas.dropFirst().reduce(areas.first ?? .nothing) { $0.union($1) }.grown(by: shapeOverlap)
        var box = GridRect.nothing
        for area in areas { box.extend(by: GridRect(covering: area)) }
        self.box = box
        rows = box.rows
        columns = box.columns
        grid = Self.grid(of: areas, over: box)
        plain = Self.plainCells(of: grid, rows: box.rows, columns: box.columns)
    }

    /// Both neighbours on a shared edge, all 4 at a corner.
    func areas(at point: MapPoint) -> AreaHits {
        let latCell = point.lat >> MapUnits.gridShift, lonCell = point.lon >> MapUnits.gridShift
        var hits = AreaHits()
        let here = area(latCell: latCell, lonCell: lonCell)
        if here != Self.none { hits.add(here) }

        let onLatEdge = point.lat & MapUnits.gridMask == 0
        let onLonEdge = point.lon & MapUnits.gridMask == 0
        guard onLatEdge || onLonEdge else { return hits }

        func add(_ area: UInt16) {
            if area != Self.none { hits.add(area) }
        }
        if onLatEdge { add(area(latCell: latCell - 1, aroundLonCell: lonCell)) }
        if onLonEdge {
            add(area(latCell: latCell, aroundLonCell: lonCell - 1))
            // A point on 180 deg lies on both sides of the seam.
            if here == Self.none { add(area(latCell: latCell, aroundLonCell: lonCell)) }
        }
        if onLatEdge, onLonEdge { add(area(latCell: latCell - 1, aroundLonCell: lonCell - 1)) }
        return hits
    }

    /// Those that a point beyond the map is on.
    func sides(of point: MapPoint) -> MapSides {
        let lon = MapUnits.nearSide(point.lon, of: bounds.centre.lon)
        var sides: MapSides = []
        if point.lat < bounds.minLat {
            sides.insert(.south)
        } else if point.lat >= bounds.maxLat {
            sides.insert(.north)
        }
        if lon < bounds.minLon { sides.insert(.west) } else if lon >= bounds.maxLon { sides.insert(.east) }
        return sides
    }

    /// `strict`, and every neighbour within the overlap: at most 1 cell, so 3x3 are enough.
    func shapeAreas(at point: MapPoint, widening strict: AreaHits) -> AreaHits {
        guard shapeOverlap > 0 else { return strict }
        let latCell = point.lat >> MapUnits.gridShift, lonCell = point.lon >> MapUnits.gridShift
        let row = Int(latCell) - Int(box.minLat), column = Int(lonCell) - Int(box.minLon)
        if row >= 0, row < rows, column >= 0, column < columns, plain[row * columns + column] { return strict }
        var hits = strict
        for dLat in Int32(-1)...1 {
            for dLon in Int32(-1)...1 {
                let near = area(latCell: latCell + dLat, aroundLonCell: lonCell + dLon)
                guard near != Self.none, !hits.contains(near) else { continue }
                let rect = areas[Int(near)]
                // A tile at 180 deg reaches across the seam.
                let seen = MapPoint(lat: point.lat, lon: MapUnits.nearSide(point.lon, of: rect.centre.lon))
                if rect.grown(by: shapeOverlap).contains(seen) { hits.add(near) }
            }
        }
        return hits
    }

    private func area(latCell: Int32, lonCell: Int32) -> UInt16 {
        let row = Int(latCell) - Int(box.minLat), column = Int(lonCell) - Int(box.minLon)
        guard row >= 0, row < rows, column >= 0, column < columns else { return Self.none }
        return grid[row * columns + column]
    }

    /// For a cell that may lie past 180 deg.
    private func area(latCell: Int32, aroundLonCell lonCell: Int32) -> UInt16 {
        let half = MapUnits.halfCircle >> MapUnits.gridShift, circle = MapUnits.circle >> MapUnits.gridShift
        return area(
            latCell: latCell,
            lonCell: lonCell >= half ? lonCell - circle : lonCell < -half ? lonCell + circle : lonCell
        )
    }

    private static func grid(of areas: [TileArea], over box: GridRect) -> [UInt16] {
        var grid = [UInt16](repeating: none, count: box.rows * box.columns)
        for (index, area) in areas.enumerated() {
            let rect = GridRect(covering: area)
            for lat in rect.span(along: .lat) {
                let row = Int(lat - box.minLat) * box.columns
                for lon in rect.span(along: .lon) { grid[row + Int(lon - box.minLon)] = UInt16(index) }
            }
        }
        return grid
    }

    private static func plainCells(of grid: [UInt16], rows: Int, columns: Int) -> [Bool] {
        grid.indices.map { at in
            let row = at / columns, column = at % columns
            guard row > 0, row < rows - 1, column > 0, column < columns - 1 else { return false }
            for near in [at - columns, at, at + columns] {
                if grid[near - 1] != grid[at] || grid[near] != grid[at] || grid[near + 1] != grid[at] { return false }
            }
            return true
        }
    }
}

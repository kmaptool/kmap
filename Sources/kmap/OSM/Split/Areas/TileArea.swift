import Foundation

/// In map units, half-open on its top edges.
struct TileArea: Equatable {
    var minLat: Int32
    var minLon: Int32
    var maxLat: Int32
    var maxLon: Int32

    init(minLat: Int32, minLon: Int32, maxLat: Int32, maxLon: Int32) {
        self.minLat = minLat
        self.minLon = minLon
        self.maxLat = maxLat
        self.maxLon = maxLon
    }

    init(bbox: BBox) {
        self.init(
            minLat: MapUnits.of(bbox.minLat),
            minLon: MapUnits.of(bbox.minLon),
            maxLat: MapUnits.of(bbox.maxLat),
            maxLon: MapUnits.of(bbox.maxLon)
        )
    }

    var bbox: BBox {
        BBox(
            minLon: MapUnits.degrees(minLon),
            minLat: MapUnits.degrees(minLat),
            maxLon: MapUnits.degrees(maxLon),
            maxLat: MapUnits.degrees(maxLat)
        )
    }

    var centre: MapPoint {
        MapPoint(lat: minLat + (maxLat - minLat) / 2, lon: minLon + (maxLon - minLon) / 2)
    }

    /// With a cell to spare: a node on 180 deg lies in the cell past it.
    var isOnThePlanet: Bool {
        let most = MapUnits.halfCircle + MapUnits.grain
        return [minLat, minLon, maxLat, maxLon].allSatisfy((-most...most).contains)
    }

    var isOnGrid: Bool { (minLat | minLon | maxLat | maxLon) & MapUnits.gridMask == 0 }

    var meetsTheSeam: Bool {
        minLon <= -MapUnits.halfCircle || maxLon >= MapUnits.halfCircle
    }

    var acrossTheSeam: TileArea? {
        let half = MapUnits.halfCircle, circle = MapUnits.circle
        var part = self
        if maxLon > half {
            part.minLon = max(minLon, half) - circle
            part.maxLon = maxLon - circle
        } else if minLon < -half {
            part.minLon = minLon + circle
            part.maxLon = min(maxLon, -half) + circle
        } else {
            return nil
        }
        return part
    }

    func contains(_ point: MapPoint) -> Bool {
        point.lat >= minLat && point.lat < maxLat && point.lon >= minLon && point.lon < maxLon
    }

    func grown(by margin: Int32) -> TileArea {
        TileArea(
            minLat: minLat - margin,
            minLon: minLon - margin,
            maxLat: maxLat + margin,
            maxLon: maxLon + margin
        )
    }

    func isMet(bySegmentFrom a: MapPoint, to b: MapPoint) -> Bool {
        if max(a.lat, b.lat) < minLat || min(a.lat, b.lat) >= maxLat { return false }
        if max(a.lon, b.lon) < minLon || min(a.lon, b.lon) >= maxLon { return false }
        if contains(a) || contains(b) { return true }
        // Met unless all 4 corners are on 1 side of the segment's line.
        let height = Int64(b.lat - a.lat), width = Int64(b.lon - a.lon)
        func side(_ lat: Int32, _ lon: Int32) -> Int64 {
            (width * Int64(lat - a.lat) - height * Int64(lon - a.lon)).signum()
        }
        let first = side(minLat, minLon)
        return first == 0 || side(minLat, maxLon) != first || side(maxLat, maxLon) != first
            || side(maxLat, minLon) != first
    }
}

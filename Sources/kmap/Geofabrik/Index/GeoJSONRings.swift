import Foundation

/// The rings in GeoJSON coordinates, which are deeper in a MultiPolygon than in a Polygon.
struct GeoJSONRings {
    private(set) var rings: [RegionRing] = []
    /// 1 per ring, as 1 box over a region across 180 deg would span the globe.
    private(set) var boxes: [BBox] = []

    init(_ coordinates: Any) { add(coordinates) }

    private mutating func add(_ node: Any) {
        guard let array = node as? [Any], !array.isEmpty, Self.point(array) == nil else { return }
        guard let first = array[0] as? [Any], Self.point(first) != nil else {
            for child in array { add(child) }
            return
        }
        var points: [RegionRing.Point] = []
        points.reserveCapacity(array.count)
        var box = BBox.empty
        for node in array {
            guard let point = (node as? [Any]).flatMap(Self.point), abs(point.lon) <= 180, abs(point.lat) <= 90
            else { continue }
            points.append(point)
            box.extend(lon: point.lon, lat: point.lat)
        }
        guard box.isValid else { return }
        boxes.append(box)
        rings.append(RegionRing(points))
    }

    /// Of any number type that JSONSerialization gives.
    private static func point(_ array: [Any]) -> RegionRing.Point? {
        guard array.count >= 2, !(array[0] is NSArray) else { return nil }
        if let lon = array[0] as? Double, let lat = array[1] as? Double { return (lon, lat) }
        if let lon = array[0] as? NSNumber, let lat = array[1] as? NSNumber {
            return (lon.doubleValue, lat.doubleValue)
        }
        return nil
    }
}

import Foundation

/// Points near each other, with their box: a device skips a group by its box alone.
struct GPIGroup {
    /// A larger one is cut in 4.
    private static let mostPoints = 128

    let points: [GPIPoint]

    /// Cut at the mean of its points, the north-west quadrant first, and each part again. Points in
    /// 1 place cannot be cut.
    static func groups(of points: [GPIPoint]) -> [GPIGroup] {
        guard points.count > mostPoints else { return [GPIGroup(points: points)] }
        var latSum = 0, lonSum = 0
        for point in points {
            latSum += Int(GPIPoint.semicircles(point.lat))
            lonSum += Int(GPIPoint.semicircles(point.lon))
        }
        let midLat = Int32(latSum / points.count), midLon = Int32(lonSum / points.count)
        var quadrants: [[GPIPoint]] = [[], [], [], []]
        for point in points {
            let isNorth = GPIPoint.semicircles(point.lat) >= midLat
            let isEast = GPIPoint.semicircles(point.lon) >= midLon
            quadrants[(isNorth ? 0 : 2) + (isEast ? 1 : 0)].append(point)
        }
        guard quadrants.allSatisfy({ $0.count < points.count }) else { return [GPIGroup(points: points)] }
        return quadrants.flatMap { $0.isEmpty ? [] : groups(of: $0) }
    }

    /// - Parameter isDrawn: whether the points are on the map, with the bitmap of the category.
    func record(isDrawn: Bool) -> Data {
        let lats = points.map { GPIPoint.semicircles($0.lat) }
        let lons = points.map { GPIPoint.semicircles($0.lon) }
        var box = Data()
        for edge in [lats.max(), lons.max(), lats.min(), lons.min()] { box += GPIRecord.i32(edge ?? 0) }
        box += GPIRecord.u32(0)
        box += GPIRecord.u16(1)
        box += Data([0])
        return GPIRecord.bytes(8, box, records: points.reduce(into: Data()) { $0 += record(of: $1, isDrawn: isDrawn) })
    }

    private func record(of point: GPIPoint, isDrawn: Bool) -> Data {
        var own = GPIRecord.i32(GPIPoint.semicircles(point.lat))
        own += GPIRecord.i32(GPIPoint.semicircles(point.lon))
        own += Data([1])
        own += GPIRecord.u16(0)
        own += GPIRecord.text(point.name)
        // The number of the bitmap. There is 1.
        let bitmap = isDrawn ? GPIRecord.bytes(4, GPIRecord.u16(0)) : Data()
        let description = point.description.isEmpty ? point.name : point.description
        return GPIRecord.bytes(2, own, records: bitmap + GPIRecord.bytes(10, GPIRecord.text(description)))
    }
}

import Foundation

/// The parts of a line that go there and back over the same points. Samples at the level itself, in
/// a row in higher ground, have such a contour round them: it has no ground inside.
enum LineFolds {
    typealias Point = (lat: Double, lon: Double)

    /// Takes them out, and points repeated in a row. Of a closed line they may be over its ends.
    static func remove(from points: inout [Point], isClosed: Bool) {
        let count = points.withUnsafeMutableBufferPointer(kept)
        points.removeLast(points.count - count)
        guard isClosed else { return }
        var ends = 0
        while count - 2 * ends > 2, isSame(points[ends + 1], points[count - ends - 2]) { ends += 1 }
        guard ends > 0 else { return }
        points.removeLast(ends)
        points.removeFirst(ends)
    }

    /// Moves the points that stay to the front, and returns their number.
    private static func kept(of points: inout UnsafeMutableBufferPointer<Point>) -> Int {
        var count = 0
        for at in points.indices {
            let point = points[at]
            if count >= 1, isSame(points[count - 1], point) { continue }
            if count >= 2, isSame(points[count - 2], point) {
                count -= 1
            } else {
                if count != at { points[count] = point }
                count += 1
            }
        }
        return count
    }

    @inline(__always)
    private static func isSame(_ a: Point, _ b: Point) -> Bool { a.lat == b.lat && a.lon == b.lon }
}

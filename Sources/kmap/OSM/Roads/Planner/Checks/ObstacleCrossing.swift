import Foundation

enum ObstacleCrossing {
    /// Degrees off a line that count as on it: 2 centimetres. A PBF has its coordinates to 1e-7.
    static let grazing = 2e-7

    /// Whether the link from `p` to `q` crosses the obstacle from `a` to `b`. A touch at an end of
    /// the link is no crossing: a road that ends at a gate in a fence starts on it. An obstacle
    /// point on the link between its ends is one.
    static func crosses(
        _ p: (Double, Double),
        _ q: (Double, Double),
        _ a: (Double, Double),
        _ b: (Double, Double)
    ) -> Bool {
        // First, as most segments near a gap are wholly to 1 side of it.
        let sa = side(p, q, a), sb = side(p, q, b)
        if sa * sb > 0 { return false }
        // The obstacle is the gap, end to end: a gate mapped as a way between the 2 roads.
        if sa == 0, sb == 0, (same(a, p) && same(b, q)) || (same(a, q) && same(b, p)) { return true }
        let sp = side(a, b, p), sq = side(a, b, q)
        if sp * sq < 0 && sa * sb < 0 { return true }
        return (sa == 0 && isInside(a, p, q)) || (sb == 0 && isInside(b, p, q))
    }

    /// Whether a place is on the line from `a` to `b`, between the 2.
    static func isOn(_ place: (Double, Double), _ a: (Double, Double), _ b: (Double, Double)) -> Bool {
        side(a, b, place) == 0 && isInside(place, a, b)
    }

    /// How often an obstacle goes through the link from `p` to `q` to its other side. A corner that
    /// only touches the link does not.
    static func passes(_ obstacle: [(Double, Double)], _ p: (Double, Double), _ q: (Double, Double)) -> Int {
        guard let start = obstacle.firstIndex(where: { side(p, q, $0) != 0 }), let last = obstacle.last else {
            return 0
        }
        // A closed one begins off the line, so that the point where it closes is like the others.
        let isClosed = obstacle[0] == last
        let points = obstacle[start...] + (isClosed ? obstacle[1..<(start + 1)] : [])
        var count = 0, was = side(p, q, obstacle[start]), isOnLink = false, isOnLine = false
        for (a, b) in zip(points, points.dropFirst()) {
            let now = side(p, q, b)
            if now == 0 {
                isOnLine = true
                isOnLink = isOnLink || isInside(b, p, q)
                continue
            }
            if now != was, isOnLine ? isOnLink : side(a, b, p) * side(a, b, q) < 0 { count += 1 }
            (was, isOnLine, isOnLink) = (now, false, false)
        }
        return count
    }

    /// Whether a place is in a triangle and not on its sides.
    static func isInside(
        _ place: (Double, Double),
        of triangle: ((Double, Double), (Double, Double), (Double, Double))
    ) -> Bool {
        let (a, b, c) = triangle, first = side(a, b, place)
        return first != 0 && first == side(b, c, place) && first == side(c, a, place)
    }

    /// The side of `v` from the line `o` to `u`: 1, -1, or 0 on it.
    private static func side(_ o: (Double, Double), _ u: (Double, Double), _ v: (Double, Double)) -> Int {
        let cross = (u.1 - o.1) * (v.0 - o.0) - (u.0 - o.0) * (v.1 - o.1)
        let span = ((u.0 - o.0) * (u.0 - o.0) + (u.1 - o.1) * (u.1 - o.1)).squareRoot()
        if cross > grazing * span { return 1 }
        if cross < -grazing * span { return -1 }
        return 0
    }

    private static func same(_ u: (Double, Double), _ v: (Double, Double)) -> Bool {
        abs(u.0 - v.0) <= grazing && abs(u.1 - v.1) <= grazing
    }

    /// Whether a point of the line from `p` to `q` is between them and not at either.
    private static func isInside(_ x: (Double, Double), _ p: (Double, Double), _ q: (Double, Double)) -> Bool {
        let dx = q.0 - p.0, dy = q.1 - p.1
        let length = (dx * dx + dy * dy).squareRoot()
        guard length > 0 else { return false }
        let along = ((x.0 - p.0) * dx + (x.1 - p.1) * dy) / length
        return along > grazing && along < length - grazing
    }
}

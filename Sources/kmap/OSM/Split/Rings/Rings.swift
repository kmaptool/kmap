import Foundation

/// The rings of a multipolygon, which can enclose a tile it has no node in.
struct Rings {
    private let closed: [[MapPoint]]
    private let boxes: [PointBox]
    private let openBox: PointBox

    init(closed: [[MapPoint]], open: [MapPoint] = []) {
        self.closed = closed
        boxes = closed.map { PointBox(round: $0) }
        openBox = PointBox(round: open)
    }

    init(of ways: [Int64], refs: [Int64: [Int64]], coords: RingCoords) {
        let assembly = RingAssembly(joining: ways.compactMap { refs[$0] })
        var closed: [[MapPoint]] = []
        var open = assembly.open.joined().compactMap { coords[$0] }
        for ring in assembly.closed {
            let points = ring.compactMap { coords[$0] }
            // A ring missing a point cannot be filled.
            if points.count == ring.count { closed.append(points) } else { open += points }
        }
        self.init(closed: closed, open: open)
    }

    func claims(_ area: TileArea) -> Bool {
        if openBox.meets(area) { return true }
        let centre = area.centre
        // Even-odd over all rings together, so holes uncount.
        var isInside = false
        for (ring, box) in zip(closed, boxes) where box.meets(area) {
            for i in 1..<ring.count {
                let a = ring[i - 1], b = ring[i]
                if area.isMet(bySegmentFrom: a, to: b) { return true }
                if Self.crosses(from: a, to: b, eastOf: centre) { isInside.toggle() }
            }
        }
        return isInside
    }

    private static func crosses(from a: MapPoint, to b: MapPoint, eastOf centre: MapPoint) -> Bool {
        guard (a.lat > centre.lat) != (b.lat > centre.lat) else { return false }
        let share = Double(centre.lat - a.lat) / Double(b.lat - a.lat)
        return Double(centre.lon) < Double(a.lon) + share * Double(b.lon - a.lon)
    }
}

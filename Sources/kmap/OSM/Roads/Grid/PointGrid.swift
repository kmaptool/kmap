import Foundation

/// Points filed by cell, those of a cell side by side in memory. Cells may share a place in it, as
/// no key is kept: what is found is only near by the box of a segment. In flat storage, so threads
/// share no reference count.
final class PointGrid: @unchecked Sendable {
    private let mask: Int
    /// The points of place `i` are `starts[i]..<starts[i + 1]`.
    private let starts: UnsafeMutablePointer<Int32>
    private let points: UnsafeMutablePointer<Int32>
    private let places: UnsafeMutablePointer<SIMD2<Double>>

    /// - Parameter given: the numbers of the points, with latitude and longitude.
    init(_ given: [(point: Int32, place: SIMD2<Double>)]) {
        var size = 1
        while size < given.count { size *= 2 }
        let mask = size - 1
        self.mask = mask
        starts = .allocate(capacity: size + 1)
        starts.initialize(repeating: 0, count: size + 1)
        points = .allocate(capacity: size)
        points.initialize(repeating: 0, count: size)
        places = .allocate(capacity: size)
        places.initialize(repeating: .zero, count: size)
        let homes = given.map { FineCells.home(FineCells.row($0.place.x), FineCells.column($0.place.y)) & mask }
        for home in homes { starts[home] += 1 }
        for at in 1...size { starts[at] += starts[at - 1] }
        // Filled from the end, which leaves each start at the first point.
        for (home, entry) in zip(homes, given).reversed() {
            starts[home] -= 1
            points[Int(starts[home])] = entry.point
            places[Int(starts[home])] = entry.place
        }
    }

    deinit {
        starts.deallocate()
        points.deallocate()
        places.deallocate()
    }

    /// The points in the box of a segment, once or more. Counted by hand: a range is slower here.
    /// - Parameter filed: the rows that have points.
    @inline(__always)
    func each(by segment: GroundSegment, in filed: ClosedRange<Int>, _ body: (Int) -> Void) {
        FineCells.each(of: segment, in: filed) { row, column in
            let home = FineCells.home(row, column) & mask
            var at = Int(starts[home])
            let end = Int(starts[home + 1])
            while at < end {
                if segment.isNear(places[at]) { body(Int(points[at])) }
                at += 1
            }
        }
    }
}

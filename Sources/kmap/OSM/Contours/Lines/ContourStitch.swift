import Foundation

/// Joins the crossings of a level into lines.
struct ContourStitch {
    let grid: ContourGrid
    /// False keeps every crossing, to compare with another tracer.
    let tidy: Bool
    /// Of the tidying.
    let flatness: Double

    /// The open lines first, from their loose ends, and then the closed ones. The order of the
    /// edges decides which end of a line is the first.
    func lines(of level: consuming ContourLevel, elevation: Int) -> [ContourLine] {
        guard !level.edge.isEmpty else { return [] }
        level.dropSweep()
        let order = ContourEdges.order(level.edge)
        var lines: [ContourLine] = []
        for isOpen in [true, false] {
            for id in order {
                let links = level.links(of: id)
                guard isOpen ? links == 1 : links > 0 else { continue }
                let path = walk(&level, from: id)
                let isClosed = path.first == path.last, points = points(of: path, isClosed: isClosed, in: level)
                guard points.count >= (isClosed ? RingAssembly.fewestNodes : ContourLine.fewestPoints) else { continue }
                lines.append(ContourLine(elevation: elevation, points: points, closed: isClosed))
            }
        }
        return lines
    }

    private func walk(_ level: inout ContourLevel, from start: Int32) -> [Int32] {
        var path = [start]
        var current = start
        while let next = level.takeNext(of: current) {
            path.append(next)
            current = next
            if next == start { break }
        }
        return path
    }

    @inline(__always)
    private func points(of path: [Int32], isClosed: Bool, in level: ContourLevel) -> [(lat: Double, lon: Double)] {
        func place(_ id: Int32) -> (lat: Double, lon: Double) {
            ContourEdges(n: grid.n).place(level.edge[Int(id)], level.along[Int(id)], in: grid)
        }
        var points = path.map(place)
        guard tidy else { return points }
        LineFolds.remove(from: &points, isClosed: isClosed)
        var line = LineTidying(flatness: flatness, capacity: points.count)
        for point in points { line.add(point) }
        return line.points
    }
}

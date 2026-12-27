import Foundation

/// Finds the nodes that lie on the line of another way and are not in it. The points are filed in
/// small cells, a band of latitude at a time, and each segment looks into those that it passes.
struct NearNodeSearch {
    private static let segmentsPerCheck = 1 << 10

    let network: RoadNetwork
    let bands: [RoadBand]
    var shouldStop: @Sendable () -> Bool = { false }

    /// The nearest segment of each way near a point, in the order of the points.
    func nodes() -> [NearNode] {
        let found = Locked([[NearNode]](repeating: [], count: bands.count))
        DispatchQueue.concurrentPerform(iterations: bands.count) { band in
            let near = nodes(in: bands[band])
            found.withLock { $0[band] = near }
        }
        return found.withLock { $0 }.flatMap { $0 }
            .sorted { ($0.point, $0.line.way, $0.line.distance) < ($1.point, $1.line.way, $1.line.distance) }
            .reduce(into: []) { kept, node in
                if let last = kept.last, last.point == node.point, last.line.way == node.line.way { return }
                kept.append(node)
            }
    }

    private func nodes(in band: RoadBand) -> [NearNode] {
        var found: [NearNode] = [], filed: [(point: Int32, place: SIMD2<Double>)] = []
        filed.reserveCapacity(RoadBand.points * 2)
        network.lat.withUnsafeBufferPointer { lat in
            network.lon.withUnsafeBufferPointer { lon in
                // A degree of longitude is shortest farthest from the equator.
                var farthest = 0.0
                for way in band.ways {
                    for point in network.points(of: Int(way)) where band.rows.contains(FineCells.row(lat[point])) {
                        filed.append((Int32(point), SIMD2(lat[point], lon[point])))
                        farthest = max(farthest, abs(lat[point]))
                    }
                }
                let margin = FineCells.margin(RepairGap.touching, at: farthest), grid = PointGrid(filed)
                var segments = 0
                for way in band.ways {
                    let points = network.points(of: Int(way))
                    segments += points.count
                    if segments > Self.segmentsPerCheck {
                        if shouldStop() { return }
                        segments = 0
                    }
                    for a in points.lowerBound..<(points.upperBound - 1) {
                        let from = SIMD2(lat[a], lon[a]), to = SIMD2(lat[a + 1], lon[a + 1])
                        grid.each(by: GroundSegment(from: from, to: to, margin: margin), in: band.rows) { point in
                            guard let distance = distance(from: point, to: a) else { return }
                            let line = NearestLine(way: way, segment: Int32(a), distance: distance)
                            found.append(NearNode(point: point, line: line))
                        }
                    }
                }
            }
        }
        return found
    }

    /// Nil where it is farther, and where the segment ends in the node itself.
    private func distance(from point: Int, to segment: Int) -> Double? {
        let ref = network.refs[point], (lat, lon) = (network.lat, network.lon)
        guard ref != network.refs[segment], ref != network.refs[segment + 1] else { return nil }
        let (distance, _) = GroundMetres.project(
            lat[point],
            lon[point],
            lat[segment],
            lon[segment],
            lat[segment + 1],
            lon[segment + 1],
            GroundMetres.perLonDegree(at: lat[point])
        )
        return distance <= RepairGap.touching ? distance : nil
    }
}

import Foundation

/// Finds the line nearest to each loose end and all those within the slip, a segment at a time.
struct LooseEndProbe {
    let network: RoadNetwork
    let ends: [RoadEnd]
    /// The nodes of the routes that are no roads. A bridge that goes on as a platform is not on the
    /// ground there.
    private let routeNodes: Set<Int64>
    /// By end, with the metres of a degree of longitude there.
    private let places: [(lat: Double, lon: Double, kx: Double)]

    init(network: RoadNetwork, ends: [RoadEnd]) {
        self.network = network
        self.ends = ends
        routeNodes = Set(network.routeRefs)
        places = ends.map { end in
            let point = network.point(of: end), lat = network.lat[point]
            return (lat, network.lon[point], GroundMetres.perLonDegree(at: lat))
        }
    }

    /// - Parameters:
    ///   - grid: the ends by the cells round them.
    ///   - nearest: the nearest line so far, by end.
    ///   - inSlip: gets those within the slip. A line may come several times.
    func take(
        _ segment: Int,
        of way: Int,
        grid: CellTable,
        nearest: UnsafeMutableBufferPointer<NearestLine?>,
        inSlip: inout [(end: Int, line: NearestLine)]
    ) {
        let a = (lat: network.lat[segment], lon: network.lon[segment])
        let b = (lat: network.lat[segment + 1], lon: network.lon[segment + 1])
        RoadGrid.cells(a.lat, a.lon, b.lat, b.lon, RoadGrid.cellDegrees) { cell in
            for index in grid.run(cell) {
                let (lat, lon, kx) = places[Int(index)]
                let (distance, _) = GroundMetres.project(lat, lon, a.lat, a.lon, b.lat, b.lon, kx)
                let isNearer = nearest[Int(index)].map { distance < $0.distance } ?? true
                guard isNearer || distance <= RepairGap.slip,
                    mayMeet(ends[Int(index)], segment: segment, of: way, at: distance)
                else { continue }
                let line = NearestLine(way: Int32(way), segment: Int32(segment), distance: distance)
                if isNearer { nearest[Int(index)] = line }
                if distance <= RepairGap.slip { inSlip.append((Int(index), line)) }
            }
        }
    }

    private func mayMeet(_ end: RoadEnd, segment: Int, of way: Int, at distance: Double) -> Bool {
        if end.way == way {
            return distance <= RepairGap.slip && isBack(end, on: segment, past: distance + RepairGap.slip)
        }
        // The end of a pier, for example, is no matter of roads farther off.
        if end.way >= network.roadCount {
            guard way < network.roadCount, distance <= RepairGap.slip else { return false }
        }
        if way >= network.roadCount {
            let node = network.refs[network.point(of: end)]
            guard distance <= RepairGap.slip, !network.refs[network.points(of: way)].contains(node) else {
                return false
            }
        }
        return network.level[Int(end.way)] == network.level[way]
            || distance <= RepairGap.slip && isMet(end, by: way, at: distance)
    }

    /// Whether an end meets a way of another level: at an end of it, or where both are on the
    /// ground, or in 1 place with it.
    private func isMet(_ end: RoadEnd, by way: Int, at distance: Double) -> Bool {
        let point = network.point(of: end)
        let lat = network.lat[point], lon = network.lon[point], kx = GroundMetres.perLonDegree(at: lat)
        let points = network.points(of: way)
        let isAtItsEnd = [points.lowerBound, points.upperBound - 1].contains {
            GroundMetres.distance(lat, lon, network.lat[$0], network.lon[$0], kx) <= RepairGap.slip
        }
        if isAtItsEnd { return true }
        // A loose end of a route is in no other one.
        guard end.way >= network.roadCount || !routeNodes.contains(network.refs[point]) else { return false }
        return distance <= RepairGap.touching || RoadLevel.mayEnd(network.level[Int(end.way)], on: network.level[way])
    }

    /// Whether a way comes back to its own segment, more than some metres of it after the end. A
    /// last segment that lies on the one before it is a fold and no loop.
    private func isBack(_ end: RoadEnd, on segment: Int, past metres: Double) -> Bool {
        var point = network.point(of: end), travelled = 0.0
        let step = end.atEnd ? -1 : 1, first = end.atEnd ? segment + 1 : segment
        guard abs(first - point) > 1 else { return false }
        let kx = GroundMetres.perLonDegree(at: network.lat[point])
        while point != first, travelled <= metres {
            let (lat, lon) = (network.lat[point], network.lon[point])
            point += step
            travelled += GroundMetres.distance(lat, lon, network.lat[point], network.lon[point], kx)
        }
        return travelled > metres
    }
}

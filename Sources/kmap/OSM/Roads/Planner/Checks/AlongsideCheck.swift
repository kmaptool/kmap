import Foundation

/// Whether a way runs beside the other line, as a pavement, and does not meet it.
struct AlongsideCheck {
    private static let halfTurnDegrees = 180.0
    /// Below this angle, and not at an end of the other line, a way may run alongside it.
    private static let shallowDegrees = 20.0
    /// Metres of the way looked back along.
    private static let lookBack = 30.0

    let network: RoadNetwork
    let limit: Double

    /// A switchback arrives as shallow as a pavement, so a shallow angle is not enough: the way is
    /// still beside the line some metres back.
    func runs(_ gap: RepairGap) -> Bool {
        let p = gap.here, kx = gap.kx
        // 1 place on the device.
        guard gap.distance > RepairGap.slip else { return false }
        guard let neighbour = neighbour(of: gap) else { return false }
        let v1 = ((p.lon - network.lon[neighbour]) * kx, (p.lat - network.lat[neighbour]) * GroundMetres.perDegree)
        let (a, b) = (gap.line.ends.0.place, gap.line.ends.1.place)
        let v2 = ((b.lon - a.lon) * kx, (b.lat - a.lat) * GroundMetres.perDegree)
        let n1 = (v1.0 * v1.0 + v1.1 * v1.1).squareRoot()
        let n2 = (v2.0 * v2.0 + v2.1 * v2.1).squareRoot()
        guard n2 > 0 else { return false }
        let cosine = abs(v1.0 * v2.0 + v1.1 * v2.1) / (n1 * n2)
        let angle = acos(max(-1, min(1, cosine))) * Self.halfTurnDegrees / .pi
        guard angle < Self.shallowDegrees, !isAtAnEnd(gap) else { return false }
        return isBesideFurtherBack(gap, reach: gap.distance + limit)
    }

    /// Whether the landing is at an end of the other line. Its other nodes are no places to join.
    private func isAtAnEnd(_ gap: RepairGap) -> Bool {
        [gap.otherRange.lowerBound, gap.otherRange.upperBound - 1].contains {
            gap.metres(gap.landing.place, (network.lat[$0], network.lon[$0])) <= RepairGap.slip
        }
    }

    /// The nearest point of the way in another place than its end.
    private func neighbour(of gap: RepairGap) -> Int? {
        let range = network.points(of: Int(gap.candidate.end.way)), step = gap.candidate.end.atEnd ? -1 : 1
        return sequence(first: gap.at + step) { $0 + step }.prefix { range.contains($0) }.first {
            network.lat[$0] != network.lat[gap.at] || network.lon[$0] != network.lon[gap.at]
        }
    }

    private func isBesideFurtherBack(_ gap: RepairGap, reach: Double) -> Bool {
        let range = network.points(of: Int(gap.candidate.end.way)), kx = gap.kx
        var i = gap.at
        let step = gap.candidate.end.atEnd ? -1 : 1
        var travelled = 0.0
        var plat = network.lat[i], plon = network.lon[i]
        while range.contains(i + step), travelled < Self.lookBack {
            i += step
            let nlat = network.lat[i], nlon = network.lon[i]
            travelled += GroundMetres.distance(plat, plon, nlat, nlon, kx)
            plat = nlat; plon = nlon
        }
        // To any part of the other way: one that goes on past its end leaves it behind.
        return gap.otherRange.dropLast().contains { a in
            let (lat, lon) = (network.lat, network.lon)
            return GroundMetres.project(plat, plon, lat[a], lon[a], lat[a + 1], lon[a + 1], kx).0 <= reach
        }
    }
}

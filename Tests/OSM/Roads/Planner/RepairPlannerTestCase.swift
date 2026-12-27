import XCTest

@testable import kmap

/// Roads and obstacles laid out by hand.
class RepairPlannerTestCase: XCTestCase {
    typealias Line = PlannerLine
    typealias Obstacle = PlannerObstacle

    let metre = 1 / GroundMetres.perDegree

    func network(_ roads: [Line], obstacles: [Obstacle] = []) -> RoadNetwork {
        var network = RoadNetwork()
        var nextRef: Int64 = 1
        for road in roads {
            for point in road.points {
                network.refs.append(nextRef)
                network.lat.append(point.lat)
                network.lon.append(point.lon)
                nextRef += 1
            }
            network.wayID.append(road.id)
            network.level.append(road.level)
            network.isPlain.append(true)
            network.start.append(Int32(network.refs.count))
        }
        for obstacle in obstacles {
            for point in obstacle.points {
                network.obstacleLat.append(point.lat)
                network.obstacleLon.append(point.lon)
            }
            network.obstacleKind.append(obstacle.kind.rawValue)
            if let known = network.vocabulary.firstIndex(of: obstacle.word) {
                network.obstacleWord.append(UInt8(known))
            } else {
                network.vocabulary.append(obstacle.word)
                network.obstacleWord.append(UInt8(network.vocabulary.count - 1))
            }
            network.obstacleHeight.append(obstacle.height)
            network.obstacleLevel.append(obstacle.level)
            network.obstacleStart.append(Int32(network.obstacleLat.count))
        }
        return network
    }

    /// The points are in metres from 45 N 33 E, to the east and to the north.
    func laid(
        _ roads: [[(Double, Double)]],
        obstacles: [(ObstacleKind, String, [(Double, Double)])] = []
    )
        -> RoadNetwork
    {
        network(
            roads.enumerated().map { Line(id: Int64($0 + 1), points: $1.map(place)) },
            obstacles: obstacles.map { Obstacle(kind: $0, word: $1, points: $2.map(place)) }
        )
    }

    /// Roads, and then ways with a route that are none, as platforms.
    func laid(_ roads: [[(Double, Double)]], routes: [[(Double, Double)]]) -> RoadNetwork {
        var network = laid(roads + routes)
        network.routeCount = routes.count
        for way in network.roadCount..<network.wayCount {
            network.followerRefs += network.refs[network.points(of: way)]
            network.followerStart.append(network.followerRefs.count)
        }
        return network
    }

    func place(_ point: (Double, Double)) -> (lat: Double, lon: Double) {
        (45 + point.1 * metre, 33 + point.0 * metre / cos(45 * .pi / 180))
    }

    func metres(_ place: (lat: Double, lon: Double)) -> (east: Double, north: Double) {
        ((place.lon - 33) * cos(45 * .pi / 180) / metre, (place.lat - 45) / metre)
    }

    func plan(
        _ network: RoadNetwork,
        limit: Double = 5,
        bridging: Bool = false,
        over terrain: Terrain? = nil,
        earlier: [RepairChange] = [],
        judged: [Int64] = [],
        onePlace: OnePlace = OnePlace()
    ) -> RepairPlan {
        let (found, loose) = LooseEndSearch(network: network, limit: limit).candidates()
        return RepairPlanner(
            network: network,
            terrain: terrain,
            bridging: bridging,
            limit: limit,
            earlier: { RegionRepairs(changes: earlier, judged: judged) },
            onePlace: onePlace
        ).plan(found, loose: loose)
    }

    /// A track ending 2 m short of a road that runs past it.
    var shortOfARoad: RoadNetwork {
        network([
            Line(id: 10, points: [(45, 33), (45, 33.002)]),
            Line(id: 11, points: [(45 + 2 * metre, 33.001), (45 + 0.002, 33.001)])
        ])
    }
}

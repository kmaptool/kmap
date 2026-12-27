import XCTest

@testable import kmap

final class RepairObstaclesTests: RepairPlannerTestCase {
    /// A cell is 10 m from west to east there, and the fence is in the third one.
    func testAFenceFarNorthIsFoundAsFarAsALinkReaches() {
        let net = network(
            [Line(id: 10, points: [(80, 33), (80, 32.999)])],
            obstacles: [Obstacle(kind: .fence, word: "fence", points: [(79.9999, 33.0011), (80.0001, 33.0011)])]
        )
        let obstacles = RepairObstacles(near: [RoadEnd(way: 0, atEnd: false)], in: net, reach: 25)
        XCTAssertEqual(obstacles.between((80, 33), (80, 33.0012), at: 0)?.word, "fence")
        XCTAssertNil(obstacles.between((80, 33), (80, 33.001), at: 0))
    }

    /// The longer road goes through more cells of the grid.
    func testAFenceIsCrossedAsOftenHoweverLongTheRoadIs() {
        let net = laid([[(0, 0), (0, -60)]], obstacles: [(.fence, "fence", [(-9, -5), (9, -5)])])
        let obstacles = RepairObstacles(near: [RoadEnd(way: 0, atEnd: false)], in: net, reach: 60)
        for north in [20.0, 60, 120] {
            let hit = obstacles.swept(from: place((0, -3)), to: place((0, north)), fixed: place((0, -60)), at: 0)
            XCTAssertNil(hit, "\(north)")
        }
        XCTAssertNotNil(obstacles.swept(from: place((0, -9)), to: place((0, 0)), fixed: place((0, -60)), at: 0))
    }

    /// Between 2 of its nodes.
    func testAWallOfAnotherLevelDoesNotShutThePlaceUnderIt() {
        for (level, isShut) in [(Int32(0), true), (1, false)] {
            let wall = Obstacle(kind: .fence, word: "wall", level: level, points: [place((0, -9)), place((0, 9))])
            let net = network([Line(id: 10, points: [place((0, 0)), place((60, 0))])], obstacles: [wall])
            let obstacles = RepairObstacles(near: [RoadEnd(way: 0, atEnd: false)], in: net, reach: 5)
            XCTAssertEqual(!obstacles.through(place((0, 0)), closing: 0).isEmpty, isShut)
        }
    }

    /// An open one has an end there, which a road may pass.
    func testARingIsShutAlsoWhereItStarts() {
        let ring = [(0.0, 0.0), (20, 0), (20, 20), (0, 20), (0, 0)]
        for (fence, isShut) in [(ring, true), (Array(ring.dropLast()), false)] {
            let net = laid([[(-2, 0), (-60, 0)]], obstacles: [(.fence, "fence", fence)])
            let obstacles = RepairObstacles(near: [RoadEnd(way: 0, atEnd: false)], in: net, reach: 5)
            XCTAssertEqual(!obstacles.through(place((0, 0)), closing: 0).isEmpty, isShut)
            XCTAssertFalse(obstacles.through(place((0, 0))).isEmpty)
        }
    }
}

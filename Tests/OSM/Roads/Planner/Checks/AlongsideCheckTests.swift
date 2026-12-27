import XCTest

@testable import kmap

final class AlongsideCheckTests: RepairPlannerTestCase {
    /// Whether way 2 runs beside a road from west to east, by its points in metres from the middle.
    private func runs(_ points: [(east: Double, north: Double)]) throws -> Bool {
        let east = metre / cos(45 * .pi / 180)
        let network = network([
            Line(id: 1, points: [(45, 33 - 200 * east), (45, 33 + 200 * east)]),
            Line(id: 2, points: points.map { (45 + $0.north * metre, 33 + $0.east * east) })
        ])
        let (found, _) = LooseEndSearch(network: network, limit: 5).candidates()
        let candidate = try XCTUnwrap(found.first { $0.end == RoadEnd(way: 1, atEnd: false) })
        let gap = try XCTUnwrap(RepairGap(candidate, in: network, after: RepairPlan()))
        return AlongsideCheck(network: network, limit: 5).runs(gap)
    }

    func testAWayIsBesideTheRoadUpToTheGapAndTheLimit() throws {
        // 2 m short of the road, so 7 m is the last place beside it.
        XCTAssertTrue(try runs([(0, 2), (40, 6.9)]))
        XCTAssertFalse(try runs([(0, 2), (40, 7.1)]))
    }

    func testAStubIsJudgedByItsOtherEnd() throws {
        XCTAssertTrue(try runs([(0, 1.2), (3, 1.5), (3, 6)]))
        XCTAssertFalse(try runs([(0, 1.2), (3, 1.5), (3, 6.5)]))
    }

    /// The road of the tests is 200 m long to each side.
    func testAWayThatGoesOnPastTheEndOfTheRoadIsNotBesideIt() throws {
        XCTAssertFalse(try runs([(198, 2), (260, 2)]))
        XCTAssertTrue(try runs([(198, 2), (140, 2)]))
    }

    /// The gap is not seen on the device.
    func testAnEndOnTheRoadIsNotBesideIt() throws {
        XCTAssertFalse(try runs([(0, 0.95), (40, 0.95)]))
        XCTAssertTrue(try runs([(0, 1.05), (40, 1.05)]))
    }

    func testAPointInThePlaceOfTheEndHasNoDirection() throws {
        XCTAssertTrue(try runs([(0, 2), (0, 2), (40, 2)]))
        XCTAssertFalse(try runs([(0, 2), (0, 2), (0, 40)]))
    }
}

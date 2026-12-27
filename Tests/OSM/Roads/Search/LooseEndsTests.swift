import XCTest

@testable import kmap

final class LooseEndsTests: XCTestCase {
    func testAnEndSharedWithAnotherWayIsNotLoose() {
        var net = RoadNetwork()
        // 2 ways meeting at node 2.
        net.refs = [1, 2, 2, 3]
        net.lat = [0, 0, 0, 0]
        net.lon = [0, 0.001, 0.001, 0.002]
        net.wayID = [10, 11]
        net.level = [0, 0]
        net.start = [0, 2, 4]

        let loose = LooseEnds(of: net).isLoose
        XCTAssertTrue(loose[0])  // way 10's first point, node 1
        XCTAssertFalse(loose[1])  // way 10's last point, node 2 -- shared
        XCTAssertFalse(loose[2])  // way 11's first point, node 2 -- shared
        XCTAssertTrue(loose[3])  // way 11's last point, node 3
    }

    func testAClosedWayHasNoLooseEnds() {
        var net = RoadNetwork()
        net.refs = [1, 2, 3, 1]
        net.lat = [0, 0, 0.001, 0]
        net.lon = [0, 0.001, 0.001, 0]
        net.wayID = [10]
        net.level = [0]
        net.start = [0, 4]
        let loose = LooseEnds(of: net).isLoose
        XCTAssertFalse(loose[0])
        XCTAssertFalse(loose[1])
    }

    func testANodeUsedInTheMiddleOfAnotherWayStillCountsAsShared() {
        var net = RoadNetwork()
        net.refs = [1, 2, 3, 4, 2, 5]
        net.lat = [0, 0, 0, 0, 0, 0]
        net.lon = [0, 0.001, 0.002, 0, 0.001, 0.003]
        net.wayID = [10, 11]
        net.level = [0, 0]
        net.start = [0, 3, 6]
        let loose = LooseEnds(of: net).isLoose
        XCTAssertTrue(loose[0])  // node 1
        XCTAssertTrue(loose[1])  // node 3
        XCTAssertTrue(loose[2])  // node 4
        XCTAssertTrue(loose[3])  // node 5
    }

    func testAnEndListedTwiceIsLoose() {
        for (refs, expected) in [
            ([1, 1, 2, 3, 3], [true, true]), ([1, 2, 3, 1, 1], [false, false]), ([1, 2, 1, 3, 3], [false, true]),
            ([1, 1], [false, false])
        ] as [([Int64], [Bool])] {
            XCTAssertEqual(LooseEnds(of: network([refs])).isLoose, expected, "\(refs)")
        }
    }

    /// A pier is no road, so the first way has an end where they meet, and the pier has none.
    func testTheEndOfAPierIsLooseWhereNoWayHasIt() {
        var net = network([[1, 2], [2, 3], [3, 4]])
        net.routeCount = 2
        XCTAssertEqual(LooseEnds(of: net).isLoose, [true, true, false, false, false, true])
        net.noExit = [4]
        XCTAssertFalse(LooseEnds(of: net).isLoose[5])
    }

    private func network(_ ways: [[Int64]]) -> RoadNetwork {
        var net = RoadNetwork()
        for (at, refs) in ways.enumerated() { net.addWay(Int64(at + 1), refs[...], level: 0) }
        return net
    }
}

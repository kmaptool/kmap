import XCTest

@testable import kmap

final class RepairVerdictTests: XCTestCase {
    func testAnObstacleWithoutAWordIsAnObstacle() {
        XCTAssertEqual(RepairVerdict.bridged("").description, "bridged over an obstacle")
        XCTAssertEqual(RepairVerdict.tooHigh("wall").description, "stopped by wall over 2 m high")
    }

    func testOnlyAClosedGapIsARepair() {
        let repairs: [RepairVerdict] = [.joined, .bridged("kerb"), .extended("kerb")]
        XCTAssertTrue(repairs.allSatisfy(\.isRepair))
        let others: [RepairVerdict] = [
            .stopped("kerb"), .tooHigh("wall"), .deadEnd, .alongside, .alreadyJoined, .sameNode, .wouldPull
        ]
        XCTAssertFalse(others.contains(where: \.isRepair))
    }
}

import XCTest

@testable import kmap

final class RepairOrderTests: XCTestCase {
    func testAnEndIsJoinedInPlaceOnlyWhereTheOtherIsFurther() {
        XCTAssertTrue(RepairOrder.isJoinedInPlace(1, partnerAt: 10))
        XCTAssertFalse(RepairOrder.isJoinedInPlace(6, partnerAt: 10), "the middle is nearer")
        XCTAssertFalse(RepairOrder.isJoinedInPlace(0, partnerAt: RepairGap.slip), "1 place on the device")
    }

    /// 2 ways north, the second to the east of the first, their ends at the given latitudes.
    private func network(_ ends: (Double, Double)) -> RoadNetwork {
        var network = RoadNetwork()
        network.wayID = [1, 2]
        network.start = [0, 2, 4]
        network.level = [0, 0]
        network.refs = [1, 2, 3, 4]
        network.lat = [0, ends.0, 0, ends.1]
        network.lon = [0, 0, 0.00001, 0.00001]
        return network
    }

    private func candidate(_ way: Int32, near other: Int32, segment: Int32, metres: Double) -> RepairCandidate {
        RepairCandidate(
            end: RoadEnd(way: way, atEnd: true),
            line: NearestLine(way: other, segment: segment, distance: metres)
        )
    }

    /// A path may be drawn either way.
    func testTheNearerEndOfARoadGoesFirst() {
        let order = RepairOrder(network: network((0.001, 0.0008)))
        for isFar in [false, true] {
            let ends = [(isFar, 40.0), (!isFar, 10)].map { atEnd, metres in
                RepairCandidate(
                    end: RoadEnd(way: 0, atEnd: atEnd),
                    line: NearestLine(way: 1, segment: 2, distance: metres)
                )
            }
            XCTAssertEqual(order.sorted(ends).map(\.line.distance), [10, 40])
        }
    }

    func testTheEndJoinedInItsPlaceGoesFirst() {
        let far = candidate(0, near: 1, segment: 2, metres: 8)
        let near = candidate(1, near: 0, segment: 0, metres: 1)
        let order = RepairOrder(network: network((0.001, 0.0008)))
        XCTAssertEqual(order.sorted([far, near]).map(\.end.way), [1, 0])
        XCTAssertEqual(order.sorted([near, far]).map(\.end.way), [1, 0])
        // The ends are close, so the order is as found.
        XCTAssertEqual(RepairOrder(network: network((0.001, 0.001))).sorted([far, near]).map(\.end.way), [0, 1])
    }
}

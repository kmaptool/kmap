import XCTest

@testable import kmap

final class BarrierWayKindTests: XCTestCase {
    func testAHighwayCountsBeforeABarrier() {
        XCTAssertEqual(BarrierWayKind.of(highway: "footway", barrier: "fence"), .path)
        XCTAssertEqual(BarrierWayKind.of(highway: "service", barrier: nil), .minor)
        XCTAssertEqual(BarrierWayKind.of(highway: "primary", barrier: nil), .major)
        XCTAssertEqual(BarrierWayKind.of(highway: nil, barrier: "hedge"), .fence)
        XCTAssertNil(BarrierWayKind.of(highway: nil, barrier: "kerb"))
        XCTAssertNil(BarrierWayKind.of(highway: nil, barrier: nil))
    }

    func testAPathCountsMost() {
        XCTAssertEqual([BarrierWayKind.path, .none, .major, .fence, .minor].max(), .path)
        XCTAssertEqual(
            [BarrierWayKind.path, .none, .major, .fence, .minor].sorted(),
            [.none, .fence, .major, .minor, .path]
        )
    }
}

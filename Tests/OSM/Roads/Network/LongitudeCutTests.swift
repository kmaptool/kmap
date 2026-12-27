import XCTest

@testable import kmap

final class LongitudeCutTests: XCTestCase {
    func testTheLongitudesOfAnExtractOnOneSideAreItsOwn() {
        for places in [[], [33.1, 34], [-180, -170], [170, 180], [-90, 90]] as [[Double]] {
            let cut = LongitudeCut(of: places)
            for lon in places { XCTAssertEqual(cut.placed(lon), lon, "\(places)") }
        }
    }

    /// Of the extract of another region.
    func testAPlaceAcross180IsBesideTheExtract() {
        XCTAssertEqual(LongitudeCut(of: [170, 179.99]).placed(-179.99), 180.01, accuracy: 1e-9)
        XCTAssertEqual(LongitudeCut(of: [-179.99, -170]).placed(179.99), -180.01, accuracy: 1e-9)
    }

    func testTheOtherSideOf180GetsATurnMore() {
        let cut = LongitudeCut(of: [177.5, 179.99, -179.99, -178.2])
        XCTAssertEqual(cut.placed(179.99), 179.99)
        XCTAssertEqual(cut.placed(-179.99), 180.01, accuracy: 1e-9)
        XCTAssertEqual(cut.placed(-178.2), 181.8, accuracy: 1e-9)
    }

    /// As Russia with Kaliningrad.
    func testTheCutIsInTheWidestGap() {
        let cut = LongitudeCut(of: [-180, -169.5] + stride(from: 27.5, through: 179.5, by: 1) + [19.6, 21.5])
        XCTAssertEqual(cut.placed(19.6), 19.6)
        XCTAssertEqual(cut.placed(-169.5), 190.5)
    }
}

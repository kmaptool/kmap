import XCTest

@testable import kmap

final class GroundCountTests: XCTestCase {
    func testObjectsAreCountedByWhatIsSeenOfThem() {
        var one = GroundCount()
        one.add(Sighting(count: 1, extent: 5), isDrawn: true)
        one.add(Sighting(count: 1, extent: 7), isDrawn: false)
        one.see(Sighting(count: 1, extent: 1), isClose: true)
        one.see(Sighting(count: 1, extent: 2), isClose: false)
        one.see(Sighting(count: 1, extent: 3), isClose: nil)
        let sum = one + one
        XCTAssertEqual([sum.present.count, sum.absent.count, sum.near.count, sum.far.count], [4, 2, 2, 2])
        XCTAssertEqual([sum.present.extent, sum.absent.extent, sum.near.extent, sum.far.extent], [16, 14, 2, 4])
    }

    func testPiecesTellWhereFewAreWhole() {
        for (whole, expected) in [(2, [5, 4]), (3, [0, 3])] {
            var one = GroundCount(), other = GroundCount()
            for _ in 0..<whole { one.add(Sighting(count: 1), isDrawn: false) }
            for _ in 0..<5 { other.add(Sighting(count: 1), isDrawn: true, isPiece: true) }
            for _ in 0..<2 { other.add(Sighting(count: 1), isDrawn: false, isPiece: true) }
            let sum = one + other
            XCTAssertEqual([sum.present.count, sum.absent.count], expected)
        }
    }

    func testWhatIsIdentifiedCloseUpIsThere() {
        XCTAssertTrue(GroundCount.of(4, absent: 30).isLeftOut(.point))
        XCTAssertFalse(GroundCount.of(4, absent: 30, near: 15).isLeftOut(.point))
        XCTAssertTrue(GroundCount.of(near: 3).isDrawn(.point))
        XCTAssertFalse(GroundCount.of(near: 2).isDrawn(.point))
    }

    func testMostIsByTheNumberOfPointsTheGroundOfAreasAndEitherOfLines() {
        for (present, absent, kinds) in [
            (Sighting(count: 77, extent: 10_000), Sighting(count: 44, extent: 22_000), [MapElementKind.polygon]),
            (Sighting(count: 5, extent: 900), Sighting(count: 95, extent: 100), [.point]),
            (Sighting(count: 5, extent: 100), Sighting(count: 95, extent: 900), [.point, .line, .polygon])
        ] {
            var count = GroundCount()
            count.add(present, isDrawn: true)
            count.add(absent, isDrawn: false)
            // How much their elements cover is not how much the objects do.
            count.see(Sighting(count: 3, extent: 9_000_000), isClose: true)
            XCTAssertEqual([.point, .line, .polygon].filter(count.isLeftOut), kinds)
        }
    }

    func testAKindIsLeftOutOrDrawnOnlyFurtherOut() {
        for (count, isLeftOut, isFurther) in [
            (GroundCount.of(absent: 9), true, false), (.of(absent: 9, far: 5), false, true),
            (.of(9, absent: 9, far: 5), false, false), (.of(absent: 2, far: 5), false, false)
        ] {
            XCTAssertEqual(count.isLeftOut(.point), isLeftOut)
            XCTAssertEqual(count.isDrawnOnlyFurtherOut(.point), isFurther)
        }
    }

    func testNowhereMeansNotOnce() {
        XCTAssertTrue(GroundCount.of(absent: 3).isNowhere)
        for count in [GroundCount.of(absent: 2), .of(1, absent: 90), .of(absent: 90, near: 1), .of(absent: 90, far: 1)]
        {
            XCTAssertFalse(count.isNowhere)
        }
    }

    func testMostlyNowhereIsMoreThanWhatIsDrawnAtAnyZoom() {
        for (count, isNowhere) in [
            (GroundCount.of(absent: 3), true), (.of(absent: 2), false), (.of(3, absent: 4), true),
            (.of(4, absent: 4), false), (.of(1, absent: 5, near: 3, far: 1), true),
            (.of(absent: 5, near: 3, far: 2), false)
        ] {
            XCTAssertEqual(count.isMostlyNowhere, isNowhere)
        }
        XCTAssertTrue(GroundCount.of(absent: 9).isUnseen)
        for count in [GroundCount.of(1), .of(near: 1), .of(far: 1)] { XCTAssertFalse(count.isUnseen) }
    }

    func testMostlyMissingIsFewerThanWhatIsNotThereAndLessOfTheGround() {
        for (present, absent, isMissing) in [
            ((2, 100.0), (3, 100.0), true), ((3, 1.0), (3, 100.0), false), ((2, 101.0), (3, 100.0), false),
            ((0, 0.0), (2, 100.0), false)
        ] {
            var count = GroundCount()
            count.add(Sighting(count: present.0, extent: present.1), isDrawn: true)
            count.add(Sighting(count: absent.0, extent: absent.1), isDrawn: false)
            count.see(Sighting(count: 50, extent: 500), isClose: true)
            XCTAssertEqual(count.isMostlyMissing, isMissing, "\(present) \(absent)")
        }
    }
}

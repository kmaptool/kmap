import XCTest

@testable import kmap

final class RemainderSightingTests: XCTestCase {
    func testACodeNeverDrawnNeedsOnlyBeDrawnOftenEnough() {
        XCTAssertFalse(RemainderSighting().maySettle(drawn: 2))
        XCTAssertTrue(RemainderSighting().maySettle(drawn: 3))
    }

    /// A region is expected at the ground's rate: 1 sighting in 21 elements is 1 more in 21, and 3
    /// take 42.
    func testACodeSeenTooLittleIsExpectedToBeSeenAsOftenAgain() {
        let rare = RemainderSighting(elements: 21, sources: 1, meant: 1)
        XCTAssertFalse(rare.maySettle(drawn: 20), "under 1 sighting more")
        XCTAssertFalse(rare.maySettle(drawn: 41), "under 3 in all")
        XCTAssertTrue(rare.maySettle(drawn: 42))
        // 2 of 2 seen: 1 element more is the third sighting.
        XCTAssertTrue(RemainderSighting(elements: 2, sources: 2, meant: 2).maySettle(drawn: 1))
        // 1 of 2 identified: 3 elements more are 1.5 sightings, 2.5 in all.
        XCTAssertFalse(RemainderSighting(elements: 2, sources: 1, meant: 1).maySettle(drawn: 3))
        XCTAssertTrue(RemainderSighting(elements: 2, sources: 1, meant: 1).maySettle(drawn: 4))
    }

    /// Zoomed-out witnesses are no sightings of elements: 1 element with 4 witnesses is 1 in 1,
    /// and a code drawn only there has no rate.
    func testWitnessesOfTheZoomedOutLevelsDoNotRaiseTheRate() {
        let coarse = RemainderSighting(elements: 1, sources: 4, meant: 4)
        XCTAssertFalse(coarse.maySettle(drawn: 1), "2 sightings in all")
        XCTAssertTrue(coarse.maySettle(drawn: 2))
        let onlyCoarse = RemainderSighting(elements: 0, sources: 2, meant: 2)
        XCTAssertFalse(onlyCoarse.maySettle(drawn: 2))
        XCTAssertTrue(onlyCoarse.maySettle(drawn: 3))
        XCTAssertFalse(RemainderSighting(elements: 0, sources: 9, meant: 9, mixed: true).maySettle(drawn: 5000))
    }

    /// Nothing identified in 1 or 2 elements is no rate; in 3 or more it is a rate of 0.
    func testNothingIdentifiedInTooFewElementsIsNoRate() {
        XCTAssertTrue(RemainderSighting(elements: 2).maySettle(drawn: 3))
        XCTAssertFalse(RemainderSighting(elements: 2).maySettle(drawn: 2))
        XCTAssertFalse(RemainderSighting(elements: 3).maySettle(drawn: 5000))
    }

    func testACodeLeftForAnotherReasonHasNoChance() {
        XCTAssertFalse(RemainderSighting(elements: 9, sources: 9, meant: 9, mixed: true).maySettle(drawn: 5000))
        XCTAssertFalse(RemainderSighting(elements: 30, sources: 30, meant: 1).maySettle(drawn: 5000))
        XCTAssertFalse(RemainderSighting(elements: 5, sources: 5, meant: 2).maySettle(drawn: 5000))
        XCTAssertTrue(
            RemainderSighting(elements: 5, sources: 4, meant: 2).maySettle(drawn: 5000),
            "half of them mean something"
        )
        XCTAssertFalse(RemainderSighting(elements: 40).maySettle(drawn: 5000))
    }
}

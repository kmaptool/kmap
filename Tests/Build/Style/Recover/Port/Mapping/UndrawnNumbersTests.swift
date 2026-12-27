import XCTest

@testable import kmap

final class UndrawnNumbersTests: XCTestCase {
    func testANumberWhoseObjectsAreLeftOutIsUndrawn() {
        XCTAssertEqual(undrawn(["shop=*": (1, 10)]), [1])
        XCTAssertEqual(undrawn(["shop=*": (10, 10)]), [], "half are drawn")
        XCTAssertEqual(undrawn(["shop=*": (0, 2)]), [], "too few to tell")
    }

    func testOneDrawnKindIsEnough() {
        XCTAssertEqual(undrawn(["shop=toys": (4, 1), "shop=boat": (0, 50)]), [])
        XCTAssertEqual(undrawn(["shop=toys": (2, 0), "shop=boat": (0, 50)]), [1], "a coincidence")
        // An object may have the number by another tag: that kind is no evidence of the number.
        XCTAssertEqual(undrawn(["natural=wood": (4, 0), "shop=boat": (0, 50)]), [1])
        XCTAssertEqual(undrawn(["natural=wood": (4, 0), "shop=boat": (0, 50)], codes: ["natural=wood": [1]]), [])
    }

    func testWhatIsDrawnOnlyFurtherOutIsNotLeftOut() {
        var count = count(0, 20)
        count.see(Sighting(count: 5, extent: 5), isClose: false)
        XCTAssertEqual(undrawn(count), [])
        count.see(Sighting(count: 5, extent: 5), isClose: true)
        XCTAssertEqual(undrawn(count), [1])
    }

    func testAStrayMatchFurtherOutTellsNothing() {
        for (absent, far, isUndrawn) in [(10, 2, true), (10, 3, false), (1000, 49, true), (1000, 50, false)] {
            var count = count(0, absent)
            count.see(Sighting(count: far, extent: Double(far)), isClose: false)
            XCTAssertEqual(undrawn(count) == [1], isUndrawn, "\(far) of \(absent)")
        }
    }

    func testANumberOfFurtherZoomsIsNotJudged() {
        XCTAssertEqual(undrawn(["shop=*": (0, 10)], close: []), [])
    }

    func testTheObjectsOfTheNumberItselfGoFirst() {
        // 1 lies over the drawn 2 in some objects, and is the number of others.
        let both = RuledNumbers(numbers: [1, 2], own: 2, isCertain: true)
        let alone = RuledNumbers(numbers: [1], own: 1, isCertain: true)
        let found = UndrawnNumbers(
            [
                GroundKind(tag: "shop=a", given: both): count(50, 0),
                GroundKind(tag: "shop=b", given: alone): count(0, 5)
            ],
            .point,
            codes: ["shop=*": [1, 2]],
            close: [1, 2]
        )
        XCTAssertEqual(found.numbers, [1])
    }

    func testAreasAreWeighedByTheGround() {
        var count = GroundCount()
        count.add(Sighting(count: 5, extent: 900), isDrawn: true)
        count.add(Sighting(count: 95, extent: 100), isDrawn: false)
        XCTAssertEqual(undrawn(count, .polygon), [])
        XCTAssertEqual(undrawn(count, .point), [1])
    }

    func testAMeaningIsLeftOutThoughTheNumberIsDrawn() {
        let given = RuledNumbers(numbers: [1], own: 1, isCertain: true)
        let found = UndrawnNumbers(
            [
                GroundKind(tag: "landuse=meadow", given: given): count(0, 50),
                GroundKind(tag: "landuse=grass", given: given): count(1, 2),
                GroundKind(tag: "natural=grassland", given: given): count(40, 1)
            ],
            .point,
            codes: ["natural=grassland": [1]],
            close: [1]
        )
        XCTAssertEqual(found.numbers, [])
        for (meanings, isLeftOut) in [
            (["landuse=meadow"], true), (["landuse=meadow", "landuse=grass"], true), (["landuse=*"], true),
            (["landuse=grass"], false), (["natural=grassland"], false),
            (["natural=grassland", "landuse=meadow"], false),
            (["shop=*"], false), ([], false)
        ] { XCTAssertEqual(found.isLeftOut(1, of: meanings), isLeftOut, "\(meanings)") }
        XCTAssertFalse(found.isLeftOut(2, of: ["landuse=meadow"]))
    }

    private func count(_ present: Int, _ absent: Int) -> GroundCount {
        var count = GroundCount()
        count.add(Sighting(count: present, extent: Double(present)), isDrawn: true)
        count.add(Sighting(count: absent, extent: Double(absent)), isDrawn: false)
        return count
    }

    private func undrawn(
        _ tags: [String: (present: Int, absent: Int)],
        codes: [String: Set<Int>] = [:],
        close: Set<Int> = [1]
    ) -> Set<Int> {
        let given = RuledNumbers(numbers: [1], own: 1, isCertain: true)
        return UndrawnNumbers(
            tags.reduce(into: [:]) {
                $0[GroundKind(tag: $1.key, given: given)] = count($1.value.present, $1.value.absent)
            },
            .point,
            codes: codes.merging(["shop=*": [1]]) { $1 },
            close: close
        ).numbers
    }

    private func undrawn(_ count: GroundCount, _ kind: MapElementKind = .point) -> Set<Int> {
        let given = RuledNumbers(numbers: [1], own: 1, isCertain: true)
        return UndrawnNumbers(
            [GroundKind(tag: "shop=*", given: given): count],
            kind,
            codes: ["shop=*": [1]],
            close: [1]
        ).numbers
    }
}

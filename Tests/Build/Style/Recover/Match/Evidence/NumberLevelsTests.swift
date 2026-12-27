import XCTest

@testable import kmap

final class NumberLevelsTests: XCTestCase {
    private let levels = MapLevels(closest: ZoomSet([24]), others: ZoomSet([22, 20, 18]))

    /// Squares of the areas of 1 number, by level.
    private func dump(_ areas: [(type: Int, level: Int, side: Int32)]) -> ElementDump {
        var dump = ElementDump()
        for (type, level, side) in areas {
            let ring = [(0, 0), (side, 0), (side, side), (0, side), (0, 0)]
                .map { GarminGrid.pack(latUnit: Int32($0.0), lonUnit: Int32($0.1)) }
            dump.elements.append(
                DumpedElement(kind: .area, type: type, from: Int32(dump.cells.count), count: Int32(ring.count))
            )
            dump.cells += ring
            dump.resolutions.append(Int16(level))
        }
        return dump
    }

    private func empty(
        _ areas: [(type: Int, level: Int, side: Int32)],
        _ type: Int,
        strays: Double = 0
    ) -> [Int] {
        Array(NumberLevels([dump(areas)], levels: levels).empty(.area, type, strays: strays))
    }

    private let others: [(type: Int, level: Int, side: Int32)] = [24, 22, 20, 18].map { (9, $0, 100) }

    func testTheZoomsOfTheLevelsWithoutTheNumberAreEmpty() {
        XCTAssertEqual(empty(others + [(1, 24, 200), (1, 20, 200)], 1), Array(0...19) + [22, 23])
        XCTAssertEqual(empty(others + [(1, 22, 200), (1, 20, 200), (1, 18, 200)], 1), [24])
        XCTAssertEqual(empty(others, 9), [])
    }

    func testANumberThatTheMapLacksIsNotTold() {
        XCTAssertEqual(empty(others, 7), [])
        XCTAssertEqual(Array(NumberLevels().empty(.area, 1)), [])
    }

    func testANumberTooSmallForALevelIsThereAsAtTheNextCloserOne() {
        XCTAssertEqual(empty(others + [(1, 24, 2), (1, 22, 2)], 1), [], "a build leaves the small ones out")
        XCTAssertEqual(empty(others + [(1, 22, 2)], 1), [24], "all are drawn close up")
        XCTAssertEqual(empty(others + [(1, 18, 2), (1, 24, 2)], 1), [])
        XCTAssertEqual(empty(others + [(1, 18, 2)], 1), Array(20...24), "nor is it between them")
        let noOthers = [(type: 1, level: 24, side: Int32(2))]
        XCTAssertEqual(empty(noOthers, 1), Array(0...23), "nothing tells of a size")
    }

    /// Paths that begin close up, with some of another rule on their number further out.
    func testAFewStraysAreNotTheNumber() {
        func areas(_ counts: [Int: Int], side: Int32) -> [(type: Int, level: Int, side: Int32)] {
            counts.flatMap { level, count in (0..<count).map { _ in (1, level, side) } }
        }
        let many = [24, 22, 20, 18].flatMap { level in (0..<401).map { _ in (9, level, Int32(100)) } }
        XCTAssertEqual(empty(many + areas([24: 200, 22: 3], side: 200), 1, strays: 0.02), Array(0...23))
        XCTAssertEqual(empty(many + areas([24: 200, 22: 4], side: 200), 1, strays: 0.02), Array(0...21))
        XCTAssertEqual(
            empty(many + areas([24: 3, 22: 200], side: 200), 1, strays: 0.02),
            Array(0...21) + [24],
            "nor close up"
        )
        XCTAssertEqual(empty(many + areas([24: 3, 22: 200], side: 2), 1, strays: 0.02), [24], "all are drawn there")
        XCTAssertEqual(empty(many + areas([24: 200, 22: 1], side: 200), 1), Array(0...21), "1 is not none")
        let large = areas([24: 100, 22: 2, 20: 2], side: 200), small = areas([24: 200], side: 2)
        XCTAssertEqual(empty(many + large + small, 1, strays: 0.02), Array(0...19), "the small ones are not missed")
        let strays = areas([22: 3], side: 2)
        XCTAssertEqual(
            empty(many + areas([24: 100], side: 200) + small + strays, 1, strays: 0.02),
            Array(0...23),
            "nor counted"
        )
        XCTAssertEqual(empty(many + small + strays, 1, strays: 0.02), [], "none of it is missed")
        let halved = areas([24: 1], side: 200) + areas([24: 9, 22: 9], side: 2)
        XCTAssertEqual(empty(many + halved, 1, strays: 0.02), Array(0...21), "most are there")
    }

    func testABandGoesOnWhereTheNumberIsDrawn() {
        let drawn = [24, 22, 20].flatMap { level in (0..<3).map { _ in (type: 1, level: level, side: Int32(200)) } }
        let small = [24, 18].map { (type: 2, level: $0, side: Int32(2)) }
        let strays = (0..<100).map { _ in (type: 3, level: 24, side: Int32(200)) } + [(type: 3, level: 22, side: 200)]
        let numbers = NumberLevels([dump(others + drawn + small + strays)], levels: levels)
        func widened(_ low: Int, _ high: Int, _ type: Int) -> ZoomBand {
            numbers.widened(ZoomBand(low: low, high: high), .area, type)
        }
        XCTAssertEqual(widened(24, 24, 1), ZoomBand(low: 20, high: 24))
        XCTAssertEqual(widened(21, 22, 1), ZoomBand(low: 20, high: 24))
        XCTAssertEqual(widened(24, 24, 2), ZoomBand(low: 24, high: 24), "none there, though none is missed")
        XCTAssertEqual(widened(24, 24, 9), ZoomBand(low: 18, high: 24), "to the coarsest level")
        XCTAssertEqual(widened(24, 24, 3), ZoomBand(low: 24, high: 24), "a stray is not the number")
        XCTAssertEqual(widened(22, 23, 7), ZoomBand(low: 22, high: 23), "the map lacks it")
        XCTAssertEqual(NumberLevels().widened(ZoomBand(low: 22, high: 23), .area, 1), ZoomBand(low: 22, high: 23))
    }

    func testAllDumpsAreCountedInAllTheirParts() {
        let many = (0..<500).map { (type: $0 + 10, level: $0 == 499 ? 22 : 24, side: Int32(5)) }
        let numbers = NumberLevels([dump(many), dump([(type: 10, level: 22, side: 5)])], levels: levels)
        XCTAssertFalse(numbers.empty(.area, 10).contains(22))
        XCTAssertTrue(numbers.empty(.area, 11).contains(22))
        XCTAssertTrue(numbers.empty(.area, 509).contains(24))
    }
}

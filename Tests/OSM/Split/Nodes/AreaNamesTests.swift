import XCTest

@testable import kmap

final class AreaNamesTests: XCTestCase {
    private func hits(_ areas: [UInt16]) -> AreaHits {
        var hits = AreaHits()
        for area in areas { hits.add(area) }
        return hits
    }

    private func shapeAreas(_ value: UInt16, in names: AreaNames) -> [UInt16] {
        names.places(of: value, forShape: true).map(names.area)
    }

    func testASetOutOfNamesSaysSoRatherThanTrapping() {
        // A plain set has 15 bits, less the value of `outside`.
        let names = AreaNames()
        for i in 0..<32767 {
            let set = [UInt16(i & 0xFFF), UInt16(i >> 12) + 0x1000]
            let value = names.name(hits(set))
            XCTAssertNotEqual(value, AreaNames.outside)
            XCTAssertEqual(names.areas(value), set, "set \(i) reads back as itself")
        }
        XCTAssertFalse(names.isFull)
        XCTAssertEqual(names.name(hits([1, 2, 3, 4, 5])), AreaNames.outside)
        XCTAssertTrue(names.isFull)
    }

    func testABandOutOfNamesSaysSoRatherThanTrapping() {
        // A band has 14 bits.
        let names = AreaNames()
        for i in 0..<16384 {
            let strict = [UInt16(i & 0xFFF)], shape = [UInt16(i & 0xFFF), UInt16(i >> 12) + 0x1000]
            let value = names.name(AreaBand(strict: hits(strict), shape: hits(shape)))
            XCTAssertEqual(names.areas(value), strict)
            XCTAssertEqual(shapeAreas(value, in: names), shape, "band \(i) reads back as itself")
        }
        XCTAssertFalse(names.isFull)
        XCTAssertEqual(names.name(AreaBand(strict: hits([1]), shape: hits([1, 2, 3]))), AreaNames.outside)
        XCTAssertTrue(names.isFull)
    }

    func testASetIsNamedOnceAndReadsBackSorted() {
        let names = AreaNames()
        let value = names.name(hits([3, 1, 2]).inOrder)
        XCTAssertEqual(names.areas(value), [1, 2, 3])
        XCTAssertEqual(names.name(hits([2, 3, 1]).inOrder), value)
        XCTAssertEqual(shapeAreas(value, in: names), [1, 2, 3], "a set has no band")
    }

    func testOneAreaNamesItselfAndOutsideNamesNone() {
        let names = AreaNames()
        XCTAssertTrue(AreaNames.isSingle(7))
        XCTAssertEqual(names.areas(7), [7])
        XCTAssertFalse(AreaNames.isSingle(AreaNames.outside))
        XCTAssertEqual(names.areas(AreaNames.outside), [])
        XCTAssertTrue(AreaNames.isSingle(UInt16(AreaNames.mostAreas)))
    }
}

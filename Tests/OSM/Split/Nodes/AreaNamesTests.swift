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
        // A plain set has 15 bits, less the values beyond the map and 16 to spare.
        let names = AreaNames()
        for i in 0..<32736 {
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

    func testNodesOf1TileOrOn1SideOfTheMapAreTogether() {
        let names = AreaNames()
        let edge = names.name(hits([1, 2])), other = names.name(hits([2, 3])), far = names.name(hits([4, 5]))
        let band = names.name(AreaBand(strict: hits([1]), shape: hits([1, 2])))
        let north = AreaNames.outside(on: .north), east = AreaNames.outside(on: .east)
        let corner = AreaNames.outside(on: [.north, .east])
        for (one, second, areTogether) in [
            (1, 1, true), (1, 2, false), (edge, 2, true), (edge, 3, false), (edge, other, true), (edge, far, false),
            (band, 1, true), (band, 2, false), (band, band, true), (AreaNames.outside, 1, false),
            (AreaNames.outside, AreaNames.outside, false), (north, north, true), (north, corner, true),
            (north, east, false), (north, AreaNames.outside, false), (north, 1, false), (corner, band, false)
        ] as [(UInt16, UInt16, Bool)] {
            XCTAssertEqual(names.areTogether(one, second), areTogether, "\(one) \(second)")
            XCTAssertEqual(names.areTogether(second, one), areTogether, "\(second) \(one)")
        }
        XCTAssertEqual(names.shapeAreas(band).sorted, [1, 2])
        XCTAssertEqual(names.shapeAreas(7).sorted, [7])
        XCTAssertEqual(names.shapeAreas(AreaNames.outside).count, 0)
    }

    func testOneAreaNamesItselfAndOutsideNamesNone() {
        let names = AreaNames()
        XCTAssertTrue(AreaNames.isSingle(7))
        XCTAssertEqual(names.areas(7), [7])
        XCTAssertFalse(AreaNames.isSingle(AreaNames.outside))
        for sides in (UInt8(0)...15).map(MapSides.init) {
            let value = AreaNames.outside(on: sides)
            XCTAssertTrue(AreaNames.isOutside(value) && !AreaNames.isSingle(value))
            XCTAssertEqual(AreaNames.sides(of: value), sides)
            XCTAssertEqual(names.areas(value), [])
        }
        XCTAssertNil(AreaNames.sides(of: 7))
        let band = names.name(AreaBand(strict: hits([1]), shape: hits([1, 2])))
        XCTAssertTrue(AreaNames.isInABand(band))
        let others: [UInt16] = [7, names.name(hits([1, 2])), AreaNames.outside, 0xc000]
        for value in others { XCTAssertFalse(AreaNames.isInABand(value), "\(value)") }
        XCTAssertNil(AreaNames.sides(of: WayTiles.spans))
        XCTAssertTrue(AreaNames.isSingle(UInt16(AreaNames.mostAreas)))
    }
}

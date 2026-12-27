import XCTest

@testable import kmap

final class ElementSizesTests: XCTestCase {
    func testTheElementsOfANumberAreCountedByLevelAndSize() {
        var sizes = ElementSizes(), more = ElementSizes()
        sizes.add(.line, 0x10, at: 24, 5)
        sizes.add(.line, 0x10, at: 22, 100)
        sizes.add(.line, 0x10, at: 22, 1)
        more.add(.line, 0x10, at: 22, 300)
        more.add(.line, 0x10, at: 20, 300)
        more.add(.area, 0x10, at: 18, 0)
        sizes.add(more)
        XCTAssertEqual(sizes.counts(.line, 0x10), [24: 1, 22: 3, 20: 1])
        XCTAssertEqual(sizes.counts(.line, 0x10, from: 7), [22: 2, 20: 1], "from 64")
        XCTAssertEqual(sizes.counts(.line, 0x10, from: 8), [22: 1, 20: 1], "from 128")
        XCTAssertEqual(sizes.counts(.line, 0x10, from: 9), [22: 1, 20: 1], "from 256")
        XCTAssertEqual(sizes.counts(.line, 0x10, from: 10), [:])
        XCTAssertEqual(sizes.counts(.area, 0x10), [18: 1])
        XCTAssertNil(sizes.counts(.point, 0x10))
        XCTAssertNil(sizes.counts(.line, 0x11))
    }

    func testTheMiddleSizeIsOfAllElementsOfTheLevel() {
        var sizes = ElementSizes()
        for (type, extent) in [(1, 0.0), (2, 1), (3, 4), (4, 5), (5, 1000)] { sizes.add(.area, type, at: 20, extent) }
        sizes.add(.area, 1, at: 18, 1)
        XCTAssertEqual(sizes.middles(.area), [20: 3, 18: 1])
        XCTAssertEqual(sizes.middles(.line), [:])
    }
}

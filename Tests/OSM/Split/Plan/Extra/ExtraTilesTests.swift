import XCTest

@testable import kmap

final class ExtraTilesTests: XCTestCase {
    func testANodeHasTheSetGivenWithIt() {
        let extra = ExtraTiles(ids: IDIndex([3, 8, 900]), sets: [7, 5, 6])
        let cursor = extra.cursor()
        let found = [Int64(2), 3, 4, 8, 900, 901, 3].map { cursor.index(of: $0).map(extra.set(at:)) }
        XCTAssertEqual(found, [nil, 7, nil, 5, 6, nil, 7])
    }

    func testAnEmptyTableHasNoSets() {
        XCTAssertTrue(ExtraTiles().isEmpty)
        XCTAssertNil(ExtraTiles().cursor().index(of: 1))
    }
}

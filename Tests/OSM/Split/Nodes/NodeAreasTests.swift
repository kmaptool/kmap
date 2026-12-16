import XCTest

@testable import kmap

final class NodeAreasTests: XCTestCase {
    func testANodeBeyondTheMapIsDistinctFromAnAbsentOne() {
        let nodes = NodeAreas(expecting: 2)
        nodes.table.append(1, AreaNames.outside)
        nodes.table.append(2, 5)
        nodes.table.seal()
        XCTAssertEqual(nodes.areas(ofNode: 1), [])
        XCTAssertEqual(nodes.areas(ofNode: 2), [5])
        XCTAssertNil(nodes.areas(ofNode: 3))
    }
}

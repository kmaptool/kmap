import XCTest

@testable import kmap

final class SightingTests: XCTestCase {
    func testPiecesOfALineAreNotCounted() {
        let seen = Sighting(count: 3, extent: 500)
        XCTAssertEqual(MapElementKind.allCases.map { seen.amount($0) }.sorted(), [3, 3, 500])
        XCTAssertEqual(seen.amount(.line), 500)
        XCTAssertEqual(seen.weight(.point), 3)
        XCTAssertEqual(seen.weight(.line), 500)
        XCTAssertEqual(seen.weight(.polygon), 500)
    }
}

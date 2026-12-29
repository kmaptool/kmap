import XCTest

@testable import kmap

final class FNV1aTests: XCTestCase {
    /// These values are in the logs of the TYP library and in the names of locks. With others each
    /// recovered style would count as edited.
    func testTheValuesStayAsTheyAreInFiles() {
        XCTAssertEqual(FNV1a.hash([]), 0xcbf2_9ce4_8422_2325)
        XCTAssertEqual(FNV1a.hash("a".utf8), 0xaf74_d84c_8601_ec8c)
        XCTAssertEqual(FNV1a.hash("kmap".utf8), 0x3bf0_abd7_35c2_8f94)
    }
}

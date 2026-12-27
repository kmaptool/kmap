import XCTest

@testable import kmap

final class TheirLookTests: XCTestCase {
    func testMostMustHaveAPicture() {
        XCTAssertTrue(TheirLook.isPicture(seen: 5, bare: 10))
        XCTAssertFalse(TheirLook.isPicture(seen: 4, bare: 10))
        XCTAssertTrue(TheirLook.isPicture(seen: 1, bare: 0))
        XCTAssertFalse(TheirLook.isPicture(seen: 0, bare: 0))
    }
}

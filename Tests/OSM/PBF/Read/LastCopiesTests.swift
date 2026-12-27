import XCTest

@testable import kmap

final class LastCopiesTests: XCTestCase {
    func testTheLastOfEachStaysInItsPlace() {
        XCTAssertEqual(LastCopies.indices(of: [Int64]()), [])
        XCTAssertEqual(LastCopies.indices(of: [1, 2, 5]), [0, 1, 2])
        XCTAssertEqual(LastCopies.indices(of: [1, 2, 2, 5]), [0, 2, 3])
        XCTAssertEqual(LastCopies.indices(of: [4, 1, 4, 3]), [1, 2, 3])
    }
}

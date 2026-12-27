import XCTest

@testable import kmap

final class RemoteCopyTests: XCTestCase {
    func testTheFirstAnswerTellsTheSize() {
        let copy = RemoteCopy()
        XCTAssertEqual([10, 10, 11, 10].map(copy.isOf), [true, true, false, true])
        let sized = RemoteCopy(size: 5)
        XCTAssertEqual([10, 5].map(sized.isOf), [false, true])
    }
}

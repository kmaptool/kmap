import XCTest

@testable import kmap

final class XpmKeyTests: XCTestCase {
    func testAKeyIsTheSlotInTheAlphabetsDigits() {
        let n = XpmKey.alphabet.count
        XCTAssertEqual(XpmKey.key(0, width: 1), "!")
        XCTAssertEqual(XpmKey.key(n + 1, width: 2), "##")
        XCTAssertEqual(XpmKey.key(1, width: 3), "!!#")
    }
}

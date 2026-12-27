import XCTest

@testable import kmap

final class WrittenHeightTests: XCTestCase {
    func testTheUnitIsRead() throws {
        for (text, metres) in [
            ("2.5", 2.5), ("2,5 m", 2.5), ("3m", 3), ("10ft", 3.048), ("10'", 3.048), ("-3", -3), ("12", 12),
            ("1,527", 1527), ("1,527.4", 1527.4), ("1.527,4", 1527.4), ("2.744,5 m", 2744.5), ("1527,4", 1527.4)
        ] {
            XCTAssertEqual(try XCTUnwrap(WrittenHeight(text)).metres, metres, accuracy: 1e-9, text)
        }
        for text in ["", ".", "1.2.3", "1.5,2,3", "tall", "m", "0x10", "1e4", "5'6\"", "3 km"] {
            XCTAssertNil(WrittenHeight(text), text)
        }
    }
}

import XCTest

@testable import kmap

final class HTTPDateTests: XCTestCase {
    func testAHeaderIsReadInEnglishAndGMT() {
        XCTAssertEqual(
            HTTPDate.date(of: "Fri, 04 Sep 2026 12:27:24 GMT"),
            Date(timeIntervalSince1970: 1_788_524_844)
        )
        for other in ["Friday, 04-Sep-26 12:27:24 GMT", "Fri Sep 4 12:27:24 2026"] {
            XCTAssertEqual(HTTPDate.date(of: other), Date(timeIntervalSince1970: 1_788_524_844), other)
        }
        XCTAssertNil(HTTPDate.date(of: "yesterday"))
    }
}

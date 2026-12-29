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

    func testAPauseIsANumberOrADate() {
        let now = Date(timeIntervalSince1970: 1_788_524_800)
        for (header, seconds) in [
            (" 120 ", 120), ("-3", 0), ("Fri, 04 Sep 2026 12:27:24 GMT", 44), ("Fri, 04 Sep 2020 12:27:24 GMT", 0),
            ("soon", nil)
        ] as [(String, Int?)] {
            XCTAssertEqual(HTTPDate.seconds(until: header, from: now), seconds, header)
        }
    }
}

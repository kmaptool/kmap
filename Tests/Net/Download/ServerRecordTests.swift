import XCTest

@testable import kmap

final class ServerRecordTests: XCTestCase {
    /// 2 servers may be on 1 computer.
    func testAServerIsAHostAndAPort() throws {
        func url(_ text: String) throws -> URL { try XCTUnwrap(URL(string: text)) }
        let record = ServerRecord()
        record.answerCame(from: try url("http://a.test:81/x"))
        XCTAssertTrue(record.hasAnswered(try url("http://a.test:81/y")))
        for other in ["http://a.test:82/x", "http://a.test/x", "http://b.test:81/x"] {
            XCTAssertFalse(record.hasAnswered(try url(other)), other)
        }
    }
}

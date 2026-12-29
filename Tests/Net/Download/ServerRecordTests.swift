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

    /// It may give the size of a file and send nothing of it.
    func testOnlyBytesBringBackAServerGivenUp() throws {
        let url = try XCTUnwrap(URL(string: "http://a.test/x")), record = ServerRecord()
        record.answerCame(from: url)
        record.wasGivenUp(url)
        record.answerCame(from: url)
        XCTAssertTrue(record.isGivenUp(url))
        XCTAssertFalse(record.hasAnswered(url))
        record.bytesCame(from: url)
        XCTAssertFalse(record.isGivenUp(url))
        XCTAssertTrue(record.hasAnswered(url))
    }

    func testAServerThatAnsweredAnotherRequestIsNotSilent() throws {
        let url = try XCTUnwrap(URL(string: "http://a.test/x")), record = ServerRecord()
        record.answerCame(from: url)
        record.wasSilent(url)
        XCTAssertTrue(record.hasAnswered(url))
        let other = ServerRecord()
        other.wasSilent(url)
        XCTAssertTrue(other.isGivenUp(url))
    }

    /// The other files of the server go on.
    func testAFileMayBeLostWithoutTheServer() throws {
        let url = try XCTUnwrap(URL(string: "http://a.test/x"))
        let hung = URLError(.timedOut), busy = DownloadError.badStatus(503), gone = DownloadError.badStatus(404)
        let known = ServerRecord(), lost = ServerRecord(), givenUp = ServerRecord()
        known.bytesCame(from: url)
        lost.wasLost(only: url)
        givenUp.wasGivenUp(url)
        for (record, error, isLost) in [
            (known, hung, false), (lost, hung, true), (lost, busy, false), (known, busy, false), (known, gone, true),
            (lost, URLError(.cancelled), false),
            (givenUp, hung, false), (givenUp, gone, true), (ServerRecord(), hung, false)
        ] as [(ServerRecord, Error, Bool)] {
            XCTAssertEqual(record.isLost(only: url, by: error), isLost, "\(error)")
        }
    }
}

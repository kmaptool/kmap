import XCTest

@testable import kmap

#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

final class RangeAnswerTests: XCTestCase {
    func testARangeAnsweredFromElsewhereIsRefused() {
        XCTAssertTrue(RangeAnswer.serves("bytes 100-199/1000", asked: "bytes=100-199"))
        XCTAssertTrue(RangeAnswer.serves("bytes 100-999/1000", asked: "bytes=100-"))
        XCTAssertFalse(RangeAnswer.serves("bytes 0-99/1000", asked: "bytes=100-199"))
        XCTAssertTrue(RangeAnswer.serves("", asked: "bytes=100-199"), "unreadable is taken on trust")
        // Past the end would overfill the part.
        XCTAssertFalse(RangeAnswer.serves("bytes 100-999/1000", asked: "bytes=100-199"))
        XCTAssertTrue(RangeAnswer.serves("bytes 100-199/*", asked: "bytes=100-199"))
    }

    func testTheWholeSizeARangeSpeaksOfIsRead() {
        XCTAssertEqual(RangeAnswer.wholeSize(in: "bytes 100-199/1200"), 1200)
        XCTAssertNil(RangeAnswer.wholeSize(in: "bytes 100-199/*"))
        XCTAssertNil(RangeAnswer.wholeSize(in: ""))
    }

    private func refusal(_ status: Int, _ headers: [String: String], asked: String?) throws -> DownloadError? {
        let url = try XCTUnwrap(URL(string: "http://127.0.0.1/x"))
        let http = try XCTUnwrap(
            HTTPURLResponse(url: url, statusCode: status, httpVersion: "HTTP/1.1", headerFields: headers)
        )
        var part = RangeSessionPart(index: 0, start: 100, end: 199, url: url, copy: RemoteCopy(size: 1000))
        part.lastModified = "Tue, 01 Dec 2026 10:00:00 GMT"
        return RangeAnswer(http, to: asked, part).refusal
    }

    func testAnAnswerIsTakenOnlyForTheBytesAskedFor() throws {
        let range = "Content-Range", date = "Last-Modified", own = "bytes 100-199/1000"
        for (status, headers, refused) in [
            (206, [range: own], nil), (206, [:], nil), (206, [range: "bytes 0-99/1000"], "ranges"),
            (200, [:], "ranges"), (206, [range: "bytes 100-199/900"], "changed"), (416, [:], "changed"),
            (206, [range: own, date: "Tue, 01 Dec 2026 10:00:00 GMT"], nil),
            (206, [range: own, date: "Wed, 02 Dec 2026 10:00:00 GMT"], "changed"), (503, [:], "status 503")
        ] as [(Int, [String: String], String?)] {
            let found: String?
            switch try refusal(status, headers, asked: "bytes=100-199") {
            case .none: found = nil
            case .rangesIgnored: found = "ranges"
            case .changedMeanwhile: found = "changed"
            case .badStatus(let status, _): found = "status \(status)"
            case let other: found = "\(String(describing: other))"
            }
            XCTAssertEqual(found, refused, "\(status) \(headers)")
        }
    }

    /// The length of a compressed answer is not that of the file.
    func testAWholeAnswerOfAnotherLengthIsRefused() throws {
        for (headers, isRefused) in [
            (["Content-Length": "100"], false), (["Content-Length": "90"], true), ([:], false),
            (["Content-Length": "90", "Content-Encoding": "gzip"], false)
        ] {
            let found = try refusal(200, headers, asked: nil)
            guard isRefused else {
                XCTAssertNil(found, "\(headers)")
                continue
            }
            guard case .wrongLength(expected: 100, got: 90) = found else { return XCTFail("\(headers)") }
        }
        XCTAssertNotNil(try refusal(416, [:], asked: nil))
    }
}

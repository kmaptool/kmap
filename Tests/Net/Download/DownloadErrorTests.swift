import XCTest

@testable import kmap

#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

final class DownloadErrorTests: XCTestCase {
    func testWhatIsOfTheFileIsNeitherPassingNorOfTheClient() {
        for code in [301, 400, 403, 404, 410, 416, 451] {
            XCTAssertTrue(DownloadError.isOfTheFile(DownloadError.badStatus(code)), "\(code)")
        }
        for code in [401, 407, 408, 425, 429, 500, 501, 503] {
            XCTAssertFalse(DownloadError.isOfTheFile(DownloadError.badStatus(code)), "\(code)")
        }
        XCTAssertTrue(DownloadError.isOfTheFile(DownloadError.wrongLength(expected: 2, got: 1)))
        XCTAssertTrue(DownloadError.isOfTheFile(URLError(.httpTooManyRedirects)))
        XCTAssertFalse(DownloadError.isOfTheFile(URLError(.timedOut)))
        XCTAssertFalse(DownloadError.isOfTheFile(CocoaError(.fileWriteOutOfSpace)))
    }

    func testAWrongLengthIsSaidToTheByte() {
        XCTAssertEqual(
            ErrorWords.of(DownloadError.wrongLength(expected: 2_900_002, got: 2_900_001)),
            "wrong size: 2900001 bytes instead of 2900002"
        )
    }
}

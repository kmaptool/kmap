import XCTest

@testable import kmap

/// The errors that a request is repeated after.
final class NetworkFaultTests: XCTestCase {
    func testADroppedConnectionIsWorthAnotherTryAndAMissingFileIsNot() {
        for code: URLError.Code in [
            .timedOut, .networkConnectionLost, .cannotConnectToHost,
            .cannotFindHost, .dnsLookupFailed, .notConnectedToInternet,
            .resourceUnavailable, .badServerResponse, .zeroByteResource, .unknown,
            .httpTooManyRedirects, .secureConnectionFailed, .cannotParseResponse
        ] {
            XCTAssertTrue(NetworkFault.isPassing(URLError(code)), "\(code)")
        }
        for code: URLError.Code in [
            .cancelled, .unsupportedURL, .badURL, .userAuthenticationRequired, .serverCertificateUntrusted,
            .cannotWriteToFile
        ] {
            XCTAssertFalse(NetworkFault.isPassing(URLError(code)), "\(code)")
        }
    }

    /// Any other failure is of the connection or of the file.
    func testAnAddressIsLeftWhereItIsOfNoUse() {
        for code: URLError.Code in [
            .timedOut, .cannotConnectToHost, .cannotFindHost, .dnsLookupFailed, .serverCertificateUntrusted
        ] {
            XCTAssertTrue(NetworkFault.isOfAddress(URLError(code)), "\(code)")
        }
        XCTAssertTrue(NetworkFault.isOfAddress(DownloadError.badStatus(403)))
        for error: Error in [URLError(.networkConnectionLost), CocoaError(.fileNoSuchFile)] {
            XCTAssertFalse(NetworkFault.isOfAddress(error), "\(error)")
        }
    }

    /// A 5xx is a failure of the server, a 4xx an answer, but for those that pass.
    func testAServerErrorIsWorthAnotherTryAndAClientErrorIsNot() {
        for code in [408, 425, 429, 500, 502, 503, 504] {
            XCTAssertTrue(NetworkFault.isPassing(DownloadError.badStatus(code)), "\(code)")
        }
        for code in [400, 401, 403, 404, 410] {
            XCTAssertFalse(NetworkFault.isPassing(DownloadError.badStatus(code)), "\(code)")
        }
    }

    func testEverythingThatIsNotTheNetworkIsLeftAlone() {
        XCTAssertFalse(NetworkFault.isPassing(DownloadError.io("no space left")))
        XCTAssertFalse(NetworkFault.isPassing(DownloadError.cancelled))
        XCTAssertFalse(NetworkFault.isPassing(CocoaError(.fileNoSuchFile)))
    }
}

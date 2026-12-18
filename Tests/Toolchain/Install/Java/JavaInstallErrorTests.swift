import XCTest

@testable import kmap

#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

final class JavaInstallErrorTests: XCTestCase {
    func testOnlyAJavaThatCannotBeHadOrDoesNotRunStepsDownToAnOlderOne() {
        XCTAssertTrue(JavaInstallError.allowsOlder(JavaInstallError.noRelease(25), than: 25))
        XCTAssertTrue(JavaInstallError.allowsOlder(JavaInstallError.doesNotRun, than: 25))
        XCTAssertTrue(JavaInstallError.allowsOlder(JavaInstallError.unsupportedMachine, than: 25))
        XCTAssertFalse(
            JavaInstallError.allowsOlder(JavaInstallError.badChecksum(expected: "a", got: "b"), than: 25)
        )
        XCTAssertFalse(JavaInstallError.allowsOlder(URLError(.timedOut), than: 25), "the network fails 21 too")
        XCTAssertFalse(JavaInstallError.allowsOlder(DownloadError.badStatus(503), than: 25), "a busy server")
        XCTAssertFalse(JavaInstallError.allowsOlder(CocoaError(.fileWriteOutOfSpace), than: 25))
    }

    func testATroubleIsDescribedInWordsAndNamesTheJavaAskedFor() {
        let missing = JavaInstallError.noRelease(25) as Error
        XCTAssertTrue(missing.localizedDescription.contains("25"), missing.localizedDescription)
        XCTAssertFalse(missing.localizedDescription.contains("error 1"), missing.localizedDescription)
    }
}

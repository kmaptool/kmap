import XCTest

@testable import kmap

final class VerifyListingTests: XCTestCase {
    func testEachFindingIsALineMarkedByItsLevel() {
        var report = MapReport(url: URL(fileURLWithPath: "/a.img"))
        report.findings = [(.ok, "size"), (.warn, "label"), (.fail, "tiles")].map {
            MapFinding($0, $1, "detail")
        }
        var data = JSONValue.null
        let out = CLICapture.of { data = VerifyListing(report: report).give() }.out
        XCTAssertEqual(
            out,
            """

            a.img
              ok    size            detail
              warn  label           detail
              FAIL  tiles           detail

            """
        )
        XCTAssertTrue(data.line().contains("\"ok\":false"))
    }
}

import XCTest

@testable import kmap

final class VerifyListingTests: XCTestCase {
    func testEachFindingIsALineMarkedByItsLevel() {
        var report = MapVerifier.Report(url: URL(fileURLWithPath: "/a.img"))
        report.findings = [(.ok, "size"), (.warn, "label"), (.fail, "tiles")].map {
            MapVerifier.Finding(level: $0, label: $1, detail: "detail")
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

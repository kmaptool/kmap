import XCTest

@testable import kmap

final class RecoverReportDataTests: XCTestCase {
    /// The prose stops at 40.
    func testEveryUncoveredCodeIsListed() throws {
        var report = RecoveryReport()
        report.frame = BBox(minLon: 20, minLat: 54, maxLon: 23, maxLat: 56)
        report.uncovered = (0..<43).map {
            PortedCode(ours: 0, theirs: $0, kind: .line, meaning: "", witnesses: 1, rivals: [])
        }
        let data = RecoverReportData.of(report, ordered: [], path: "/a.img", out: nil)
        let object = try XCTUnwrap(
            JSONSerialization.jsonObject(with: Data(data.line().utf8)) as? [String: Any]
        )
        XCTAssertEqual((object["uncovered"] as? [Any])?.count, 43)
        XCTAssertEqual(object["frame"] as? [String: Double], ["minLat": 54, "minLon": 20, "maxLat": 56, "maxLon": 23])
        XCTAssertTrue(object["out"] is NSNull)
    }
}

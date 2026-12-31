import XCTest

@testable import kmap

final class RecoverGroundTests: GroundTestCase {
    private var img: URL { directory.appendingPathComponent("x.img") }

    /// With enough codes on the coastal region.
    private func report() -> RecoveryReport {
        var left = RecoveryRemainder(codes: 100, never: 3), tallied: [Int: Int] = [:]
        for code in 0..<3 {
            let slot = Evidence.slot(.point, 0x2a00 + code)
            left.seen[slot] = RemainderSighting()
            tallied[slot] = 5
        }
        left.drawn = [SubdivisionTally(box: box([34, 45, 34.2, 45.2]), codes: tallied)]
        var out = RecoveryReport()
        out.remainder = left
        out.drawn = drawn([[33, 44.3, 36.6, 46.2]])
        return out
    }

    func testNoRegionIsOfferedAfterOneThatSettledNothing() async throws {
        let ground = RecoverGround(img: img, index: try index()), report = report()
        XCTAssertEqual(GroundChoice.worth(after: report, index: ground.index)?.region.id, "coastal")
        let more = await ground.more(after: report, since: report.remainder)
        XCTAssertNil(more?.region.id)
    }

    func testAReportWithoutARemainderOffersNoRegion() async {
        let more = await RecoverGround(img: img, index: RegionIndex()).more(after: RecoveryReport(), since: nil)
        XCTAssertNil(more?.region.id)
    }

    func testWithoutARegionToDownloadTheDataOnDiskHasToDo() async throws {
        let ground = RecoverGround(img: img, index: try index()), frame = box([0, 0, 1, 1])
        guard case .takeAny = try await ground.missing(over: frame, isShort: true) else { return XCTFail("short") }
        guard case .none(let reason) = try await ground.missing(over: frame, isShort: false) else {
            return XCTFail("no data")
        }
        XCTAssertEqual(reason, t("no region kmap can download overlaps this map (%@)", frame.display))
    }
}

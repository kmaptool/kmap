import XCTest

@testable import kmap

final class PointRescueTests: XCTestCase {
    func testAGuessByPlaceGoesOnlyToAPointNoExtractAnsweredAtAll() {
        func rescue(_ at: Int, _ way: Int64, _ shop: String) -> RescuedPoint {
            RescuedPoint(at: at, kind: .point, type: 0x2e00, way: way, tags: ["shop": shop])
        }
        // 0 nothing answered; 1 matched exactly by a later extract; 2 ambiguous.
        var table: [UInt8] = [
            EvidenceMatch.unmatched.rawValue, EvidenceMatch.matched.rawValue, EvidenceMatch.ambiguous.rawValue
        ]
        var evidence = Evidence()
        table.withUnsafeMutableBufferPointer { matches in
            // The first extract's guess for point 0 stands.
            PointRescue.settle(
                [rescue(0, 10, "bakery"), rescue(1, 11, "kiosk"), rescue(2, 12, "florist"), rescue(0, 13, "butcher")],
                matches: matches,
                into: &evidence
            )
        }
        XCTAssertEqual(evidence.codes["P2e00"]?.sources.keys.sorted(), [10])
        XCTAssertEqual(
            table,
            [EvidenceMatch.matched.rawValue, EvidenceMatch.matched.rawValue, EvidenceMatch.ambiguous.rawValue]
        )
    }
}

import XCTest

@testable import kmap

final class ClaimRankingTests: XCTestCase {
    func testClaimsOfOneCodeMergeAndKeepOnlyTheirSteadyZooms() throws {
        let rule = ClaimedRule(
            lines: [],
            codes: [
                (0x0a, 10, [1, 2], ["highway=track": 10], [22: 10]),
                (0x0a, 5, [2, 3], ["highway=track": 3, "highway=path": 2], [22: 3, 18: 1]),
                (0x07, 4, [9], [:], [22: 4])
            ]
        )
        let out = ClaimRanking.claimsByCode(rule)
        let track = try XCTUnwrap(out[0x0a])
        XCTAssertEqual(track.weight, 15)
        XCTAssertEqual(track.ids, [1, 2, 3])
        XCTAssertEqual(track.tags, ["highway=track": 13, "highway=path": 2])
        XCTAssertEqual(track.resolutions, [22: 13])
        XCTAssertEqual(out[0x07]?.weight, 4)
    }

    func testAZoomGoesToTheCodeDrawingItMost() {
        let out = ClaimRanking.ownedZooms([
            0x01: claim(0x01, 12, ids: [1, 2], at: [22: 10, 23: 2]),
            0x02: claim(0x02, 8, ids: [7, 8], at: [23: 8])
        ])
        XCTAssertEqual(out[0x01]?.resolutions, [22: 10])
        XCTAssertEqual(out[0x02]?.resolutions, [23: 8])
    }

    func testALoserPaintingTheSameElementsKeepsItsZoomAsALayer() {
        let out = ClaimRanking.ownedZooms([
            0x01: claim(0x01, 10, ids: [1, 2, 3, 4], at: [22: 10]),
            0x02: claim(0x02, 4, ids: [1, 2, 3], at: [22: 4])
        ])
        XCTAssertEqual(out[0x02]?.resolutions, [22: 4])
    }

    func testACodeOwningNothingIsDroppedAndATieGoesToTheLowerCode() {
        let out = ClaimRanking.ownedZooms([
            0x05: claim(0x05, 5, ids: [1], at: [22: 5]),
            0x03: claim(0x03, 5, ids: [9], at: [22: 5])
        ])
        XCTAssertEqual(Set(out.keys), [0x03])
    }

    func testCodesWithNoZoomsKeepTheirClaims() {
        let out = ClaimRanking.ownedZooms([
            0x01: claim(0x01, 5, ids: [1], at: [:]),
            0x02: claim(0x02, 3, ids: [2], at: [:])
        ])
        XCTAssertEqual(Set(out.keys), [0x01, 0x02])
    }

    func testZoomedOutStrokesGoToTheOverviewAndAStrayOneIsDropped() {
        let enough = DeriveThresholds.fewestStroke
        let out = ClaimRanking.rankedClaims([
            0x01: claim(0x01, 100, ids: [1], at: [24: 100]),
            0x02: claim(0x02, enough + 8, ids: [2], at: [20: enough + 8]),
            0x03: claim(0x03, enough, ids: [3], at: [18: enough]),
            0x04: claim(0x04, enough - 1, ids: [4], at: [19: enough - 1])
        ])
        XCTAssertEqual(out.ranked.map(\.type), [0x01])
        XCTAssertEqual(out.overview.map(\.type), [0x02, 0x03])
    }

    func testTheLadderTakesTheOverviewAndLayersButNeverTheRulesOwnCode() throws {
        let ladder = ClaimRanking.ladder(
            over: try line("highway=track [0x0a resolution 22]"),
            base: claim(0x0a, 10, ids: [1], at: [22: 10]),
            overview: [claim(0x0a, 20, ids: [1], at: [18: 20]), claim(0x10e0b, 20, ids: [1], at: [18: 20])],
            layers: [claim(0x11f14, 5, ids: [1], at: [22: 5])],
            known: [:]
        )
        XCTAssertEqual(ladder.map(\.type), [0x10e0b, 0x11f14])
        XCTAssertEqual(ladder.map(\.resolutions), [[18: 20], [22: 5]])
    }

    func testLayersWithNoOverviewCarryNoZooms() throws {
        let ladder = ClaimRanking.ladder(
            over: try line("highway=track [0x0a resolution 22]"),
            base: claim(0x0a, 10, ids: [1], at: [22: 10]),
            overview: [],
            layers: [claim(0x11f14, 5, ids: [1], at: [22: 5])],
            known: [:]
        )
        XCTAssertEqual(ladder.map(\.type), [0x11f14])
        XCTAssertEqual(ladder.map(\.resolutions), [[:]])
    }

    func testABareRuleIsPaintedLikeTheOthersOnItsCodeWithoutTheirRouting() throws {
        let ladder = ClaimRanking.ladder(
            over: try line("junction=roundabout [0x0a resolution 22]"),
            base: claim(0x0a, 10, ids: [1], at: [22: 10]),
            overview: [],
            layers: [],
            known: ["lines:a": [(0x0a, [22: 1]), (0x07, [20: 1]), (0x10e0b, [18: 3])]]
        )
        XCTAssertEqual(ladder.map(\.type), [0x10e0b])
    }

    private func claim(_ type: Int, _ weight: Int, ids: Set<Int64>, at resolutions: [Int: Int]) -> CodeClaim {
        (type, weight, ids, [:], resolutions)
    }

    private func line(_ text: String) throws -> DefaultRuleLine {
        try XCTUnwrap(DefaultRuleLine(file: "lines", text: text))
    }
}

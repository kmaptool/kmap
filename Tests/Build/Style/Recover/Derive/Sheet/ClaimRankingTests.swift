import XCTest

@testable import kmap

final class ClaimRankingTests: XCTestCase {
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
            0x02: claim(0x02, 5, ids: [1, 2, 3], at: [22: 5])
        ])
        XCTAssertEqual(out[0x02]?.resolutions, [22: 5])
    }

    /// A border along some of the rivers.
    func testACodeOverAFewOfTheElementsIsNoLayer() {
        for (count, isLayer) in [(49, false), (50, true)] {
            let out = ClaimRanking.ownedZooms([
                0x01: claim(0x01, 500, ids: Set(1...500), at: [21: 100, 24: 500]),
                0x02: claim(0x02, count, ids: Set(1...Int64(count)), at: [21: count])
            ])
            XCTAssertEqual(out[0x02] != nil, isLayer)
            XCTAssertEqual(out[0x01]?.resolutions, [21: 100, 24: 500])
        }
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

    func testABareCodeTakesNoZoomFromAPicture() {
        let claims = [
            0x02: claim(0x02, 60, ids: [1, 2], at: [22: 10, 24: 50]),
            0x10e04: claim(0x10e04, 45, ids: [3, 4], at: [22: 13, 24: 28])
        ]
        XCTAssertEqual(ClaimRanking.rankedClaims(claims).ranked.first?.type, 0x02)
        let area = ClaimRanking.rankedClaims(claims, bare: [0x02])
        XCTAssertEqual(area.ranked.map(\.type), [0x10e04])
        XCTAssertEqual(area.ranked.first?.resolutions, [22: 13, 24: 28])
        let road = ClaimRanking.rankedClaims(claims, bare: [0x02], isRoad: true)
        XCTAssertEqual(road.ranked.map(\.type), [0x02, 0x10e04])
        XCTAssertEqual(road.ranked.last?.resolutions, [22: 13, 24: 28])
    }

    /// A ferry of 8 witnesses is seen further out than the bare road it lies on.
    func testTheOnlyPictureIsNotZoomedOut() {
        let out = ClaimRanking.rankedClaims(
            [
                0x1a: claim(0x1a, 7, ids: [1, 2], at: [24: 7]),
                0x11f1a: claim(0x11f1a, 8, ids: [1, 2], at: [21: 5])
            ],
            bare: [0x1a],
            isRoad: true
        )
        XCTAssertEqual(out.ranked.map(\.type), [0x11f1a, 0x1a])
        XCTAssertTrue(out.overview.isEmpty)
    }

    func testARarePictureLeavesTheBareCodeItsZooms() {
        let out = ClaimRanking.rankedClaims(
            [
                0x02: claim(0x02, 60, ids: [1, 2], at: [22: 60]),
                0x10e04: claim(0x10e04, 6, ids: [3, 4], at: [22: 6])
            ],
            bare: [0x02]
        )
        XCTAssertEqual(out.ranked.map(\.type), [0x02])
    }

    func testTheLadderTakesTheOverviewAndLayersButNeverTheOwnCodeOfARoad() throws {
        let ladder = ClaimRanking.ladder(
            over: try line("highway=track [0x0a road_class=0 road_speed=1 resolution 22]"),
            base: claim(0x0a, 10, ids: [1], at: [22: 10]),
            overview: [claim(0x0a, 20, ids: [1], at: [18: 20]), claim(0x10e0b, 20, ids: [1], at: [18: 20])],
            layers: [claim(0x11f14, 5, ids: [1], at: [22: 5])],
            known: SheetLadders()
        )
        XCTAssertEqual(ladder.map(\.type), [0x10e0b, 0x11f14])
        XCTAssertEqual(ladder.map(\.resolutions), [[18: 20], [22: 5]])
    }

    func testAnOverviewOnTheOwnCodeOfAnotherRuleIsAStroke() throws {
        let ladder = ClaimRanking.ladder(
            over: try line("waterway=river [0x1f resolution 18]"),
            base: claim(0x10a02, 10, ids: [1], at: [24: 10]),
            overview: [claim(0x1f, 20, ids: [1], at: [18: 20])],
            layers: [],
            known: SheetLadders()
        )
        XCTAssertEqual(ladder.map(\.type), [0x1f])
    }

    func testTheClosestTakesAlongWhatIsOverTheSameObjects() {
        let near = claim(0x01, 20, ids: [1, 2, 3], at: [24: 20]), over = claim(0x02, 9, ids: [2, 3], at: [20: 9])
        let other = claim(0x03, 30, ids: [7, 8, 9], at: [20: 30])
        XCTAssertEqual(ClaimRanking.alikeClosest([1: near, 2: over, 3: other]).keys.sorted(), [1, 2])
        XCTAssertEqual(ClaimRanking.alikeClosest([:]).count, 0)
    }

    func testLayersWithNoOverviewCarryNoZooms() throws {
        let ladder = ClaimRanking.ladder(
            over: try line("highway=track [0x0a resolution 22]"),
            base: claim(0x0a, 10, ids: [1], at: [22: 10]),
            overview: [],
            layers: [claim(0x11f14, 5, ids: [1], at: [22: 5])],
            known: SheetLadders()
        )
        XCTAssertEqual(ladder.map(\.type), [0x11f14])
        XCTAssertEqual(ladder.map(\.resolutions), [[:]])
    }

    func testABareRuleIsPaintedLikeTheOthersOnItsCodeWithoutTheirRouting() throws {
        var known = SheetLadders()
        known.note(
            try line("highway=track [0x0a resolution 22]"),
            on: 0x0a,
            [(0x0a, [22: 1]), (0x07, [20: 1]), (0x10e0b, [18: 3])],
            weight: 9
        )
        let ladder = ClaimRanking.ladder(
            over: try line("junction=roundabout [0x0a resolution 22]"),
            base: claim(0x0a, DeriveThresholds.fewestOutright - 1, ids: [1], at: [22: 5]),
            overview: [],
            layers: [],
            known: known
        )
        XCTAssertEqual(ladder.map(\.type), [0x10e0b])
        let told = ClaimRanking.ladder(
            over: try line("junction=roundabout [0x0a resolution 22]"),
            base: claim(0x0a, DeriveThresholds.fewestOutright, ids: [1], at: [22: 6]),
            overview: [],
            layers: [],
            known: known
        )
        XCTAssertTrue(told.isEmpty, "its own objects have no stroke over them")
    }

    private func claim(_ type: Int, _ weight: Int, ids: Set<Int64>, at resolutions: [Int: Int]) -> CodeClaim {
        (type, weight, ids, [:], resolutions)
    }

    private func line(_ text: String) throws -> DefaultRuleLine {
        try XCTUnwrap(DefaultRuleLine(file: "lines", text: text))
    }

    func testTheCodesSeenClosestAreAllTold() {
        let claims =
            [
                0x1c: (0x1c, 50, [1, 2], ["a=b": 50], [20: 10, 24: 40]),
                0x17: (0x17, 90, [3, 4], ["a=b": 90], [22: 10, 24: 80]),
                0x18: claim(0x18, 99, ids: [5, 6], at: [22: 99])
            ] as [Int: CodeClaim]
        XCTAssertEqual(ClaimRanking.seenClosest(claims).map(\.type), [0x17, 0x1c])
        XCTAssertEqual(ClaimRanking.seenClosest(claims, bare: [0x17]).map(\.type), [0x1c])
        let unknown = claims.merging([0x19: claim(0x19, 60, ids: [7], at: [:])]) { $1 }
        XCTAssertEqual(ClaimRanking.seenClosest(unknown).map(\.type), [0x17, 0x19, 0x1c])
    }

    func testABareCodeIsToldAfterThePicturesForWhatNoneOfThemDraws() {
        func claim(_ type: Int, _ weight: Int, _ tag: String) -> CodeClaim {
            (type, weight, [Int64(type)], [tag: weight], [24: weight])
        }
        let claims = [
            0x50: claim(0x50, 9, "natural=wood"), 0x51: claim(0x51, 10, "landuse=forest"),
            0x52: claim(0x52, 10, "natural=wood")
        ]
        XCTAssertEqual(ClaimRanking.seenClosest(claims, bare: [0x51, 0x52]).map(\.type), [0x50, 0x51])
    }

    /// Asphalt in towns and gravel between them.
    func testLinesOwnAZoomByTheirLength() {
        let streets = tally([22: (40, 60), 24: (100, 100)]), roads = tally([22: (30, 390), 24: (60, 400)])
        let claims = [0x04: streets, 0x0b: roads].map { claim($0, $1.count, ids: [Int64($0)], at: $1.zooms) }
        let byType = Dictionary(uniqueKeysWithValues: claims.map { ($0.type, $0) })
        func owned(_ lengths: [Int: ZoomTally]) -> [Int: [Int]] {
            ClaimRanking.ownedZooms(byType, drawn: lengths).mapValues { $0.resolutions.keys.sorted() }
        }
        XCTAssertEqual(owned([0x04: streets, 0x0b: roads]), [0x0b: [22, 24]])
        XCTAssertEqual(owned([:]), [0x04: [22, 24]])
        XCTAssertEqual(owned([0x0b: roads]), [0x04: [22, 24]], "the length of 1 of them is not known")
    }

    /// Of short lines few are recognized further out.
    func testCodesAreComparedWhereBothAreSeenClosest() {
        let short = claim(0x04, 100, ids: [1], at: [20: 5, 22: 100]),
            long = claim(0x05, 10, ids: [2], at: [20: 9, 22: 10])
        let far = claim(0x06, 20, ids: [3], at: [18: 20, 20: 6])
        let owned = ClaimRanking.ownedZooms([0x04: short, 0x05: long, 0x06: far])
        XCTAssertEqual(owned.mapValues { $0.resolutions.keys.sorted() }, [0x04: [22], 0x06: [18, 20]])
    }

    /// Lakes: large ones with a picture of their own, and small ones with another further out.
    func testTheCodeOfTheZoomCloserUpStaysWhileItIsNotOfFew() {
        let close = tally([21: (12, 5), 22: (150, 70), 24: (1900, 120)])
        for (count, extent, zooms) in [(343, 27.0, [22, 24]), (343, 141, [24]), (300, 141, [22, 24])] {
            let further = tally([20: (200, 60), 21: (330, 80), 22: (count, extent)])
            let drawn = [0x3c: close, 0x3d: further]
            let claims = drawn.map { claim($0, $1.count, ids: [Int64($0)], at: $1.zooms) }
            let byType = Dictionary(uniqueKeysWithValues: claims.map { ($0.type, $0) })
            let owned = ClaimRanking.ownedZooms(byType, drawn: drawn, kind: .polygon)
            XCTAssertEqual(owned[0x3c]?.resolutions.keys.sorted(), zooms, "\(count) \(extent)")
            XCTAssertEqual(owned[0x3d]?.resolutions.keys.sorted(), [20, 21, 22].filter { !zooms.contains($0) })
        }
        let drawn = [0x3c: close, 0x3d: tally([22: (150, 70)])]
        let owned = ClaimRanking.ownedZooms(
            [0x3c: claim(0x3c, 1900, ids: [1], at: [24: 1900]), 0x3d: claim(0x3d, 150, ids: [2], at: [22: 150])],
            drawn: drawn,
            kind: .polygon
        )
        XCTAssertEqual(owned[0x3d]?.resolutions.keys.sorted(), [22], "the other claims nothing there")
    }

    private func tally(_ zooms: [Int: (count: Int, extent: Double)]) -> ZoomTally {
        ZoomTally(
            count: zooms.values.map(\.count).max() ?? 0,
            zooms: zooms.mapValues(\.count),
            extents: zooms.mapValues(\.extent)
        )
    }
}

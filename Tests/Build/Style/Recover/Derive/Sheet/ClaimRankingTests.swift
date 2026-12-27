import XCTest

@testable import kmap

final class ClaimRankingTests: XCTestCase {
    func testClaimsOfOneCodeMergeAndKeepOnlyTheirSteadyZooms() throws {
        let rule = ClaimedRule(
            kind: .line,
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

    func testThePictureOfTheRecoveredStyleLeadsWithWhatLiesOnTheSameObjects() {
        let claims = [
            0x10e01: claim(0x10e01, 100, ids: [1, 2, 3, 4], at: [22: 100]),
            0x10e06: claim(0x10e06, 90, ids: [7, 8], at: [22: 90])
        ]
        let picture = claim(0x10e03, 5, ids: [1, 2], at: [22: 5])
        XCTAssertEqual(Set(ClaimRanking.led(by: picture, claims).keys), [0x10e01, 0x10e03])
        XCTAssertEqual(ClaimRanking.led(by: nil, claims).count, 2)
        XCTAssertEqual(ClaimRanking.led(by: claims[0x10e06], claims).count, 2, "a claim already")
    }

    /// Residential and unclassified roads have 1 number, and the recovered style paints it as the latter.
    func testAPictureOfFewObjectsOfTheRuleDoesNotLead() {
        let claims = [0x10e01: claim(0x10e01, 100, ids: [1, 2], at: [24: 100])]
        let picture = claim(0x10e03, 9, ids: [7, 8], at: [24: 9])
        for (count, led) in [(49, 0x10e01), (50, 0x10e03)] {
            let drawn = [0x10e01: ZoomTally(count: 100), 0x10e03: ZoomTally(count: count)]
            XCTAssertEqual(Array(ClaimRanking.led(by: picture, claims, among: drawn).keys), [led])
        }
        XCTAssertEqual(ClaimRanking.led(by: picture, claims, among: [0x10e01: ZoomTally(count: 9)]).count, 1)
    }

    func testTheClaimsAreThoseOfTheCodesThatDrewTheObjectsOfTheNumber() {
        let claims = [
            0x50: claim(0x50, 100, ids: [1], at: [22: 100]),
            0x57: claim(0x57, 20, ids: [2], at: [22: 20])
        ]
        let told = ClaimRanking.told(claims, by: [0x57: ZoomTally(count: 7), 0x60: ZoomTally(count: 3)])
        XCTAssertEqual(told.mapValues(\.weight), [0x57: 7])
        XCTAssertEqual(told[0x57]?.resolutions, [22: 20])
        XCTAssertEqual(
            ClaimRanking.told(claims, by: [0x60: ZoomTally(count: 3)]).mapValues(\.weight),
            [0x50: 100, 0x57: 20]
        )
        XCTAssertEqual(ClaimRanking.told(claims, by: [:]).count, 2)
        // The objects of the number are those of another rule where the strongest is not among them.
        for (code, weights) in [(0x57, [0x50: 100, 0x57: 20]), (0x50, [0x50: 7])] {
            let told = ClaimRanking.told(claims, by: [code: ZoomTally(count: 7)], isOwn: false)
            XCTAssertEqual(told.mapValues(\.weight), weights)
        }
        // Where the objects of the rule tell of zooms, they go before all that the code draws.
        let own = ClaimRanking.told(claims, by: [0x50: ZoomTally(count: 9, zooms: [22: 9, 23: 1])])
        XCTAssertEqual(own[0x50]?.resolutions, [22: 9])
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

    func testFurtherOutTheCodesSeenCloseUpAreNeighbours() {
        let claims = [
            0x10: claim(0x10, 30, ids: [1, 2], at: [20: 25, 21: 5]),
            0x11: claim(0x11, 20, ids: [3, 4], at: [21: 10, 24: 10])
        ]
        XCTAssertEqual(ClaimRanking.furtherOut(claims, than: [24], picture: nil).keys.sorted(), [0x10])
        let own = ClaimRanking.furtherOut(claims, than: [24], picture: 0x11)
        XCTAssertEqual(own.keys.sorted(), [0x10, 0x11])
        XCTAssertEqual(own[0x11]?.resolutions, [21: 10])
        XCTAssertTrue(
            ClaimRanking.furtherOut([0x11: claim(0x11, 9, ids: [1], at: [24: 9])], than: [24], picture: 0x11).isEmpty
        )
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

    private func member(_ type: Int, _ kinds: [String: Int], at zooms: [Int]) -> [Int: CodeClaim] {
        let weight = kinds.values.reduce(0, +)
        return [
            type: (type, weight, [Int64(type)], kinds, Dictionary(uniqueKeysWithValues: zooms.map { ($0, weight) }))
        ]
    }

    func testANumberOfAFewKindsIsTheirsAloneWhereNoneDrawsMostOfTheFamily() {
        let drawn = ["amenity=church": 10, "amenity=bank": 6, "amenity=bar": 5]
        let church = member(0x10, ["amenity=church": 10], at: [24])
        let shared = ClaimRanking.shared(church, among: drawn)
        XCTAssertTrue(shared.whole.isEmpty)
        XCTAssertEqual(shared.own.map(\.kinds), [["amenity=church"]])
        XCTAssertEqual(shared.own.map(\.claims.keys.first), [0x10])
        for (banks, isWhole) in [(2, true), (3, false)] {
            let common = ClaimRanking.shared(church, among: ["amenity=church": 10, "amenity=bank": banks])
            XCTAssertEqual(common.whole.keys.sorted(), isWhole ? [0x10] : [], "\(banks) are drawn otherwise")
            XCTAssertEqual(common.own.map(\.kinds), isWhole ? [] : [["amenity=church"]])
        }
        let several = member(0x10, ["amenity=church": 9, "amenity=pub": 1], at: [24])
        XCTAssertEqual(ClaimRanking.shared(several, among: ["amenity=pub": 1]).own.count, 0)
        let few = ["amenity=church": 9, "amenity=pub": 1, "amenity=bank": 11]
        XCTAssertEqual(ClaimRanking.shared(several, among: few).own.map(\.kinds), [["amenity=church", "amenity=pub"]])
        let most = ["amenity=church": 9, "amenity=pub": 1, "amenity=bank": 10]
        XCTAssertTrue(ClaimRanking.shared(several, among: most).own.isEmpty, "half of them, of 2 kinds")
        XCTAssertTrue(ClaimRanking.shared(church, among: [:]).own.isEmpty, "nothing is known of the kinds")
        XCTAssertTrue(ClaimRanking.shared([:], among: drawn).own.isEmpty)
    }

    func testLayersOverTheSameKindsStayTogether() {
        let drawn = ["amenity=bank": 10, "amenity=church": 10, "amenity=pub": 30]
        let claims = member(0x10, ["amenity=church": 10], at: [24])
            .merging(member(0x11, ["amenity=church": 10], at: [24])) { $1 }
            .merging(member(0x12, ["amenity=bank": 10], at: [24])) { $1 }
        let shared = ClaimRanking.shared(claims, among: drawn)
        XCTAssertEqual(shared.own.map(\.kinds), [["amenity=bank"], ["amenity=church"]])
        XCTAssertEqual(shared.own.map { $0.claims.keys.sorted() }, [[0x12], [0x10, 0x11]])
    }

    func testBesideANumberOfTheFamilyOnlyThoseSeenFurtherOutAreApart() {
        let drawn = ["shop=bakery": 40, "shop=books": 5, "shop=sports": 8]
        let family = member(0x20, ["shop=bakery": 40, "shop=books": 5], at: [24])
        let far = member(0x21, ["shop=sports": 8], at: [21, 22]), near = member(0x22, ["shop=sports": 8], at: [22, 24])
        let apart = ClaimRanking.shared(family.merging(far) { $1 }, among: drawn)
        XCTAssertEqual(apart.whole.keys.sorted(), [0x20])
        XCTAssertEqual(apart.own.map(\.kinds), [["shop=sports"]])
        XCTAssertTrue(ClaimRanking.shared(family.merging(near) { $1 }, among: drawn).own.isEmpty)
        let stroke = member(0x21, ["shop=bakery": 8], at: [21, 22])
        let layered = ClaimRanking.shared(family.merging(stroke) { $1 }, among: drawn)
        XCTAssertEqual(layered.whole.keys.sorted(), [0x20, 0x21], "the family draws this kind too")
        XCTAssertTrue(layered.own.isEmpty)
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

    func testCodesAreSeenAtAZoomOrItIsNotKnown() {
        func claim(_ type: Int, _ zooms: [Int: Int]) -> [Int: CodeClaim] { [type: (type, 5, [1], [:], zooms)] }
        for (claims, isSeen) in [
            (claim(1, [21: 5, 23: 2]), true), (claim(1, [19: 5, 21: 2]), false), (claim(1, [:]), true), ([:], false),
            (claim(1, [19: 5]).merging(claim(2, [24: 1])) { $1 }, true)
        ] {
            XCTAssertEqual(ClaimRanking.isSeen(claims, at: [23, 24]), isSeen)
        }
    }

    private func tally(_ zooms: [Int: (count: Int, extent: Double)]) -> ZoomTally {
        ZoomTally(
            count: zooms.values.map(\.count).max() ?? 0,
            zooms: zooms.mapValues(\.count),
            extents: zooms.mapValues(\.extent)
        )
    }

    /// The zooms that the claims keep.
    private func telling(_ drawn: [Int: ZoomTally], _ kind: MapElementKind) -> [Int: [Int]] {
        let claims = drawn.map { code, seen in claim(code, seen.count, ids: [Int64(code)], at: seen.zooms) }
        let drawn = kind == .point ? drawn.mapValues { ZoomTally(count: $0.count, zooms: $0.zooms) } : drawn
        return ClaimRanking.telling(
            Dictionary(uniqueKeysWithValues: claims.map { ($0.type, $0) }),
            bare: [],
            among: drawn
        )
        .mapValues { $0.resolutions.keys.sorted() }
    }

    /// Big woods are 1 of 10 and most of the ground, hiking routes a few of the paths.
    func testACodeOfFewKeepsTheZoomsThatItIsToldBy() {
        let big = tally([20: (10, 900), 22: (10, 900), 24: (10, 900)]), small = tally([22: (100, 100), 24: (100, 100)])
        let drawn = [0x01: big, 0x02: small]
        XCTAssertEqual(telling(drawn, .polygon), [0x01: [20, 22, 24], 0x02: [22, 24]], "an area is told by either")
        XCTAssertEqual(telling(drawn, .point), [0x01: [24], 0x02: [22, 24]])
        XCTAssertEqual(telling(drawn, .line), [0x01: [20, 22, 24], 0x02: [22, 24]], "a line is told by either")
        let few = tally([20: (10, 9), 22: (10, 9), 24: (10, 9)])
        let three = [0x01: few, 0x02: tally([24: (90, 9)]), 0x03: tally([22: (90, 9)])]
        XCTAssertEqual(telling(three, .point)[0x01], [24], "beside 2 others, at the closest")
        XCTAssertEqual(telling([0x01: tally([20: (10, 1)]), 0x02: tally([24: (100, 100)])], .point)[0x01], [20])
        // A border along rivers, whose number changes with the zoom.
        let border = tally([20: (12, 90), 21: (12, 90), 22: (12, 90), 23: (12, 90), 24: (12, 30)])
        let rivers = [0x01: border, 0x02: tally([23: (99, 900), 24: (99, 900)]), 0x03: tally([21: (99, 900)])]
        XCTAssertEqual(telling(rivers, .line)[0x01], [24], "of few wherever it is beside them")
        XCTAssertEqual(
            ClaimRanking.telling([5: claim(5, 9, ids: [], at: [20: 9])], bare: [], among: [:]).count,
            1
        )
    }

    /// Pharmacies: the cross for those open all night close up, and further out for all.
    func testACodeOfFewCloseUpIsTheLookOfAllWhereItDrawsMore() {
        for (further, kept) in [(30, [20, 21]), (15, [20, 21]), (14, [24]), (9, [24])] {
            let few = tally([20: (further, 1), 21: (further, 1), 24: (10, 1)])
            XCTAssertEqual(telling([0x01: few, 0x02: tally([24: (50, 9)])], .point)[0x01], kept, "\(further)")
        }
        let one = tally([20: (10, 1), 21: (60, 1), 24: (10, 1)])
        XCTAssertEqual(telling([0x01: one, 0x02: tally([24: (50, 9)])], .point)[0x01], [21])
        let again = tally([21: (35, 1), 22: (60, 1), 23: (60, 1), 24: (10, 1)])
        let others = tally([22: (200, 9), 24: (200, 9)])
        XCTAssertEqual(telling([0x01: again, 0x02: others], .point)[0x01], [23], "of few again further out")
        for (last, kept) in [(20, [21, 22, 23]), (19, [22, 23]), (9, [22, 23])] {
            let fading = tally([21: (last, 1), 22: (40, 1), 23: (80, 1), 24: (45, 1)])
            XCTAssertEqual(
                telling([0x01: fading, 0x02: tally([24: (400, 9)])], .point)[0x01],
                kept,
                "fewer are recognized further out"
            )
        }
    }
}

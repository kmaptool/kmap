import XCTest

@testable import kmap

final class MeaningChoiceTests: DeriveTestCase {
    func testAFamilyMarkIsReadByItsKey() {
        var seed: Int64 = 0
        let report = derive([
            "L11f00": forCode(
                .line,
                0x11f00,
                seed: &seed,
                [
                    (["highway": "trunk"], 10),
                    (["highway": "trunk_link"], 2),
                    (["highway": "residential"], 2),
                    (["highway": "steps"], 2)
                ]
            )
        ])
        XCTAssertEqual(report.outcomes["L11f00"]?.status, .resolved)
        XCTAssertTrue(
            report.sheet.contains("+ highway=trunk [0x11f00"),
            "the member it is sure of"
        )
        XCTAssertFalse(
            report.sheet.contains("+ highway=trunk_link"),
            "two sightings do not re-aim a rule, family or no family"
        )
    }

    func testTwoHalfFamiliesAreStillMixed() {
        var seed: Int64 = 0
        let report = derive([
            "L11f00": forCode(
                .line,
                0x11f00,
                seed: &seed,
                [
                    (["highway": "trunk"], 8),
                    (["highway": "trunk_link"], 2),
                    (["railway": "rail"], 7),
                    (["highway": "residential"], 2)
                ]
            )
        ])
        XCTAssertEqual(report.outcomes["L11f00"]?.status, .mixed)
        XCTAssertEqual(report.sheet, "")
    }

    func testAHandfulOutOfThousandsIsNotAMeaning() {
        var seed: Int64 = 0
        let report = derive(
            [
                "P1210": forCode(
                    .point,
                    0x1210,
                    seed: &seed,
                    [
                        (["barrier": "lift_gate"], 400),
                        (["highway": "crossing"], 8)
                    ]
                )
            ],
            ground: ["barrier=lift_gate": 900, "highway=crossing": 3500]
        )
        XCTAssertTrue(
            report.sheet.contains("barrier=lift_gate"),
            "what the code is really for still earns its rule"
        )
        XCTAssertFalse(
            report.sheet.contains("highway=crossing"),
            "eight of three and a half thousand is the matcher brushing past"
        )
    }

    func testAHandfulOutOfAHandfulIsAMeaning() {
        var seed: Int64 = 0
        let report = derive(
            [
                "P1211": forCode(
                    .point,
                    0x1211,
                    seed: &seed,
                    [
                        (["barrier": "lift_gate"], 400),
                        (["amenity": "photo_booth"], 8)
                    ]
                )
            ],
            ground: ["barrier=lift_gate": 900, "amenity=photo_booth": 9]
        )
        XCTAssertTrue(
            report.sheet.contains("amenity=photo_booth"),
            "eight of nine is how a style draws a rare thing"
        )
    }

    func testAnUncountedGroundLeavesTheJudgementAsItWas() {
        var seed: Int64 = 0
        let report = derive([
            "P1212": forCode(
                .point,
                0x1212,
                seed: &seed,
                [
                    (["barrier": "lift_gate"], 400),
                    (["highway": "crossing"], 8)
                ]
            )
        ])
        XCTAssertTrue(report.sheet.contains("highway=crossing"))
    }

    func testARuleIsNotInventedFromOneSighting() {
        var seed: Int64 = 0
        let report = derive([
            "L10f15": forCode(
                .line,
                0x10f15,
                seed: &seed,
                [(["aerialway": "yes"], 1)]
            )
        ])
        XCTAssertEqual(report.outcomes["L10f15"]?.status, .singleWitness)
        XCTAssertEqual(report.sheet, "")
    }

    func testAStrayMatchDoesNotClaimAMeaningFromTheCodeThatDrawsIt() {
        var seed: Int64 = 0
        let report = derive([
            "L10e11": forCode(.line, 0x10e11, seed: &seed, [(["highway": "path"], 400)]),
            "L10407": forCode(
                .line,
                0x10407,
                seed: &seed,
                [
                    (["railway": "rail"], 170),
                    (["highway": "path"], 17)
                ]
            )
        ])
        XCTAssertEqual(report.outcomes["L10407"]?.status, .resolved)
        XCTAssertTrue(
            report.sheet.contains("+     [0x10407 resolution 22]"),
            "the railway rule is re-aimed, since that is what it draws"
        )
        XCTAssertFalse(
            report.sheet.contains("+ highway=path [0x10407"),
            "and the strays do not take the path rule with them"
        )
        XCTAssertTrue(report.sheet.contains("+ highway=path [0x10e11"))
    }

    func testAGenericMarkClaimsTheWholeFamilyItDraws() {
        var seed: Int64 = 0
        let report = derive([
            "Lf": forCode(
                .line,
                0x0f,
                seed: &seed,
                [
                    (["highway": "trunk"], 40),
                    (["highway": "trunk_link"], 30),
                    (["highway": "residential"], 20),
                    (["railway": "rail"], 10),
                    (["highway": "steps"], 5)
                ]
            )
        ])
        XCTAssertEqual(report.outcomes["Lf"]?.status, .resolved)
        for member in [
            "+ highway=trunk [0x0f", "+ highway=trunk_link [0x0f",
            "+ highway=residential [0x0f", "+ highway=steps"
        ] {
            XCTAssertTrue(report.sheet.contains(member), "\(member) is part of what it draws")
        }
    }

    func testALoneWitnessDoesNotArgueWithACrowd() {
        var seed: Int64 = 0
        let report = derive([
            "L11619": forCode(.line, 0x11619, seed: &seed, [(["highway": "trunk"], 97)]),
            "L11605": forCode(.line, 0x11605, seed: &seed, [(["highway": "trunk"], 1)])
        ])
        XCTAssertEqual(report.outcomes["L11605"]?.status, .singleWitness)
        XCTAssertFalse(report.sheet.contains("0x11605"))
        XCTAssertTrue(report.sheet.contains("+ highway=trunk [0x11619"))
    }

    func testScatterStaysMixed() {
        var seed: Int64 = 0
        let report = derive([
            "Lf": forCode(
                .line,
                0x0f,
                seed: &seed,
                [
                    (["highway": "trunk"], 2),
                    (["highway": "trunk_link"], 2),
                    (["highway": "residential"], 2),
                    (["railway": "rail"], 2),
                    (["highway": "steps"], 2)
                ]
            )
        ])
        XCTAssertEqual(report.outcomes["Lf"]?.status, .mixed)
        XCTAssertEqual(report.outcomes["Lf"]?.meant, 10, "how many witnesses meant anything is kept")
        XCTAssertEqual(report.sheet, "")
    }

    func testAHandfulOfSightingsIsSaidToBeAHandful() {
        var seed: Int64 = 0
        let report = derive([
            "Lf": forCode(
                .line,
                0x0f,
                seed: &seed,
                [
                    (["highway": "trunk"], 2),
                    (["highway": "residential"], 1)
                ]
            )
        ])
        XCTAssertEqual(report.outcomes["Lf"]?.status, .singleWitness)
        XCTAssertEqual(report.outcomes["Lf"]?.meant, 3)
        XCTAssertEqual(report.sheet, "")
    }

    func testASideTagOfSomethingWeDrawGetsNoRuleOfItsOwn() {
        var seed: Int64 = 0
        let report = derive([
            "A2e": forCode(
                .area,
                0x2e,
                seed: &seed,
                [
                    (["landuse": "forest"], 1380),
                    (["natural": "coastline"], 78)
                ]
            )
        ])
        XCTAssertEqual(report.outcomes["A2e"]?.status, .resolved)
        XCTAssertTrue(report.sheet.contains("+ landuse=forest [0x2e"))
        XCTAssertFalse(
            report.sheet.contains("natural=coastline"),
            "the rule that would have drawn every coast as sand"
        )
    }

    func testAnEvenSplitIsAGeneralizationCodeNotNoise() {
        var seed: Int64 = 0
        let report = derive([
            "Lf": forCode(
                .line,
                0x0f,
                seed: &seed,
                [
                    (["highway": "trunk"], 12),
                    (["highway": "residential"], 9)
                ]
            )
        ])
        XCTAssertEqual(report.outcomes["Lf"]?.status, .resolved)
        XCTAssertTrue(report.sheet.contains("+ highway=trunk [0x0f"))
        XCTAssertTrue(report.sheet.contains("+ highway=residential [0x0f"))
    }

    func testAHandfulAtACoarseZoomIsNotAStroke() {
        var seed: Int64 = 0
        var trunk = forCode(.line, 0x02, seed: &seed, [(["highway": "trunk"], 50)])
        for id in trunk.sources.keys { trunk.sightings[id] = SourceSighting(resolution: 24) }
        trunk.resolutions = [24: 50]
        var brushed = forCode(.line, 0x0f, seed: &seed, [(["highway": "trunk"], 4)])
        for id in brushed.sources.keys { brushed.sightings[id] = SourceSighting(resolution: 20) }
        brushed.resolutions = [20: 4]
        let report = derive(["L2": trunk, "Lf": brushed])
        XCTAssertFalse(report.sheet.contains("0x0f"), report.sheet)
    }

    /// Few ways are recognized zoomed out.
    func testAFewOfAllMakeAStrokeOfOtherZooms() {
        var seed: Int64 = 0
        var codes: [String: CodeEvidence] = [:]
        for (key, code, count, zoom) in [("L2", 0x02, 600, 24), ("Lf", 0x0f, 21, 20)] {
            var seen = forCode(.line, code, seed: &seed, [(["highway": "trunk"], count)])
            for id in seen.sources.keys { seen.sightings[id] = SourceSighting(resolution: zoom) }
            seen.resolutions = [zoom: count]
            codes[key] = seen
        }
        let levels = MapLevels(closest: ZoomSet([24]), others: ZoomSet([22, 20]))
        var report = RecoveryReport()
        XCTAssertNoThrow(
            try StyleDerivation(evidence: Evidence(codes: codes, levels: levels), rules: rules).derive(into: &report)
        )
        XCTAssertTrue(report.sheet.contains("0x0f"), report.sheet)
    }

    /// - Parameter seen: by code, the tag, the count and the zoom of its objects.
    private func sheet(_ seen: [(code: Int, tag: String, count: Int, zoom: Int)]) throws -> String {
        var seed: Int64 = 0
        var codes: [String: CodeEvidence] = [:]
        for one in seen {
            let key = Evidence.key(.line, one.code)
            var code = forCode(.line, one.code, seed: &seed, [(["highway": one.tag], one.count)])
            for id in code.sources.keys { code.sightings[id] = SourceSighting(resolution: one.zoom) }
            if let held = codes[key] {
                code.sources.merge(held.sources) { $1 }
                code.sightings.merge(held.sightings) { $1 }
                code.elements += held.elements
                code.resolutions = held.resolutions
            }
            code.resolutions[one.zoom, default: 0] += one.count
            codes[key] = code
        }
        let levels = MapLevels(closest: ZoomSet([24]), others: ZoomSet([22, 20]))
        var report = RecoveryReport()
        try StyleDerivation(evidence: Evidence(codes: codes, levels: levels), rules: rules).derive(into: &report)
        return report.sheet
    }

    /// 1 number: housing close up, main roads further out.
    func testAMeaningIsJudgedAtItsOwnZooms() throws {
        let sheet = try sheet([
            (0x10f00, "residential", 500, 24), (0x10f00, "trunk", 15, 20), (0x10e01, "trunk", 600, 24)
        ])
        XCTAssertTrue(sheet.contains("+ highway=trunk [0x10f00 "), sheet)
    }

    /// The same number close up for a few.
    func testAStrokeOfAZoomWithoutTheOtherIsNoStray() throws {
        for (count, isStroke) in [(15, true), (11, false)] {
            let sheet = try sheet([
                (0x10f00, "trunk", 5, 24), (0x10f00, "trunk", count, 20), (0x10e01, "trunk", 600, 24)
            ])
            XCTAssertEqual(sheet.contains("+ highway=trunk [0x10f00 resolution 20-"), isStroke, sheet)
        }
        let others = try sheet([
            (0x10f00, "trunk", 5, 24), (0x10f00, "trunk", 15, 20), (0x10f00, "residential", 90, 20),
            (0x10e01, "trunk", 600, 24)
        ])
        XCTAssertFalse(others.contains("+ highway=trunk [0x10f00 "), "the number is for other roads there")
    }

    func testAStrokeOfTheZoomsOfTheOthersIsAStray() throws {
        let sheet = try sheet([
            (0x10f00, "trunk", 15, 20), (0x10e01, "trunk", 600, 20), (0x10e01, "residential", 500, 24)
        ])
        XCTAssertTrue(sheet.contains("+ highway=trunk [0x10e01 "), sheet)
        XCTAssertFalse(sheet.contains("+ highway=trunk [0x10f00 "), sheet)
    }

    /// Garages have no rule of ours, and share the number of the houses.
    func testAKindWithoutARuleIsDrawnByTheNumberThatDrawsMostOfIt() throws {
        for (garages, built, there, isRule) in [
            (20, 0, GroundCount.of(30), true), (20, 0, .of(50), false), (5, 0, .of(5), false), (20, 10, .of(18), true),
            (20, 15, .of(9), false), (20, 0, .of(3, absent: 90), false),
            (20, 0, .of(30, absent: 9), true), (20, 0, .of(30, absent: 10), false)
        ] {
            var seed: Int64 = 0
            let houses = forCode(
                .area,
                0x13,
                seed: &seed,
                [
                    (["building": "yes"], 900), (["landuse": "garages"], garages - built),
                    (["landuse": "garages", "building": "garages"], built)
                ]
            )
            var report = RecoveryReport()
            try StyleDerivation(
                evidence: Evidence(codes: ["A13": houses]),
                rules: rules,
                undrawn: UndrawnRules(rules: .of([(["landuse": "garages"], there)], .area, in: folder))
            ).derive(into: &report)
            XCTAssertEqual(
                report.sheet.contains("+ landuse=garages"),
                isRule,
                "\(garages) \(built) \(there.present.count): " + report.sheet
            )
        }
    }

    func testAYardIsNotAStrayOfTheBuildingsStandingInIt() {
        var seed: Int64 = 0
        let report = derive([
            "A13": forCode(
                .area,
                0x13,
                seed: &seed,
                [
                    (["building": "yes"], 300),
                    (["building": "yes", "power": "substation"], 60)
                ]
            ),
            "A25": forCode(.area, 0x25, seed: &seed, [(["power": "substation"], 10)])
        ])
        XCTAssertEqual(report.outcomes["A25"]?.status, .resolved)
        XCTAssertTrue(
            report.sheet.contains("+ power=substation & building!=* [0x25"),
            report.sheet
        )
    }
}

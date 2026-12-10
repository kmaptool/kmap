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
        for id in trunk.sources.keys { trunk.sourceZoom[id] = 24 }
        trunk.resolutions = [24: 50]
        var brushed = forCode(.line, 0x0f, seed: &seed, [(["highway": "trunk"], 4)])
        for id in brushed.sources.keys { brushed.sourceZoom[id] = 20 }
        brushed.resolutions = [20: 4]
        let report = derive(["L2": trunk, "Lf": brushed])
        XCTAssertFalse(report.sheet.contains("0x0f"), report.sheet)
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

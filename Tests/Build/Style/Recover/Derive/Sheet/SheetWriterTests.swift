import XCTest

@testable import kmap

final class SheetWriterTests: DeriveTestCase {
    func testAForeignCodeRewritesItsRule() {
        var seed: Int64 = 0
        let report = derive([
            "A52": forCode(
                .area,
                0x52,
                seed: &seed,
                [(["landuse": "forest"], 10)]
            )
        ])
        XCTAssertEqual(report.outcomes["A52"]?.status, .resolved)
        XCTAssertEqual(
            report.sheet,
            """
            @@ polygons
            - landuse=forest & leaf_type=needleleaved [0x57 resolution 22]
            + landuse=forest & leaf_type=needleleaved [0x52 resolution 22]
            @@ polygons
            - landuse=forest [0x50 resolution 19]
            + landuse=forest [0x52 resolution 19]
            """
        )
    }

    func testALayeredStyleStacksContinueLines() {
        // 2 codes over the same ways are layers; the seed is wound back so both witness the same
        // elements.
        var seed: Int64 = 0
        let casing = forCode(.line, 0x10206, seed: &seed, [(["highway": "residential"], 40)])
        seed = 0
        let fill = forCode(.line, 0x11615, seed: &seed, [(["highway": "residential"], 90)])
        let report = derive(["L10206": casing, "L11615": fill])
        XCTAssertEqual(
            report.sheet,
            """
            @@ lines
            - highway=residential [0x06 road_class=0 road_speed=2 resolution 22]
            + highway=residential [0x10206 resolution 22 continue]
            + highway=residential [0x11615 resolution 22 continue]
            + highway=residential [0x06 road_class=0 road_speed=2 resolution 22]
            """,
            "both their strokes are drawn, and the road underneath still routes"
        )
    }

    func testARoadKeepsALineItCanRouteOn() {
        var seed: Int64 = 0
        let report = derive([
            "L11f16": forCode(
                .line,
                0x11f16,
                seed: &seed,
                [(["highway": "trunk"], 500)]
            )
        ])
        XCTAssertEqual(
            report.sheet,
            """
            @@ lines
            - highway=trunk [0x02 road_class=4 road_speed=5 resolution 15]
            + highway=trunk [0x11f16 resolution 15 continue]
            + highway=trunk [0x02 road_class=4 road_speed=5 resolution 15]
            """
        )
    }

    func testAPlainTypeJustTakesTheRule() {
        var seed: Int64 = 0
        let report = derive([
            "L0d": forCode(
                .line,
                0x0d,
                seed: &seed,
                [(["highway": "trunk"], 500)]
            )
        ])
        XCTAssertEqual(
            report.sheet,
            """
            @@ lines
            - highway=trunk [0x02 road_class=4 road_speed=5 resolution 15]
            + highway=trunk [0x0d road_class=4 road_speed=5 resolution 15]
            """
        )
    }

    func testACodeCoveringAFamilyClaimsBothRules() {
        var seed: Int64 = 0
        let report = derive([
            "L10202": forCode(
                .line,
                0x10202,
                seed: &seed,
                [
                    (["highway": "trunk"], 70),
                    (["highway": "trunk_link"], 20)
                ]
            )
        ])
        XCTAssertEqual(report.outcomes["L10202"]?.status, .resolved)
        XCTAssertTrue(report.sheet.contains("- highway=trunk [0x02"))
        XCTAssertTrue(report.sheet.contains("+ highway=trunk [0x10202"))
        XCTAssertTrue(report.sheet.contains("- highway=trunk_link [0x09"))
        XCTAssertTrue(report.sheet.contains("+ highway=trunk_link [0x10202"))
    }

    func testARuleWrittenOverTwoLinesIsStillReAimed() {
        var seed: Int64 = 0
        let report = derive([
            "L11519": forCode(
                .line,
                0x11519,
                seed: &seed,
                [(["railway": "rail"], 40)]
            )
        ])
        XCTAssertEqual(report.outcomes["L11519"]?.status, .resolved)
        XCTAssertEqual(
            report.sheet,
            """
            @@ lines
            - (railway=rail | railway=tram) & !(tunnel=yes)
            -     [0x14 resolution 22]
            + (railway=rail | railway=tram) & !(tunnel=yes)
            +     [0x11519 resolution 22]
            """,
            "both lines in the anchor, both written back — half a rule left behind is"
                + " what mkgmap calls a stack size of zero"
        )
    }

    func testARuleWhoseConditionRepeatsAnchorsNothing() {
        // 2 rules open with the same condition, so no substitution is offered.
        var seed: Int64 = 0
        let report = derive([
            "L1161c": forCode(
                .line,
                0x1161c,
                seed: &seed,
                [(["highway": "corridor"], 30)]
            )
        ])
        XCTAssertFalse(report.sheet.contains("highway=corridor [0x17"))
        XCTAssertFalse(report.sheet.contains("- highway=corridor"))
    }

    func testACodeStandingForTwoMeaningsGetsBothRules() {
        var seed: Int64 = 0
        let report = derive([
            "A1e": forCode(
                .area,
                0x1e,
                seed: &seed,
                [
                    (["historic": "archaeological_site"], 86),
                    (["historic": "ruins"], 70)
                ]
            )
        ])
        XCTAssertEqual(report.outcomes["A1e"]?.status, .resolved)
        XCTAssertTrue(report.sheet.contains("+ historic=archaeological_site [0x1e"))
        XCTAssertTrue(report.sheet.contains("+ historic=ruins [0x1e"))
    }

    func testTwoCodesOverDifferentElementsAreNotLayers() {
        var seed: Int64 = 0
        let report = derive([
            "L11f12": forCode(.line, 0x11f12, seed: &seed, [(["highway": "path"], 30)]),
            "L10e11": forCode(.line, 0x10e11, seed: &seed, [(["highway": "path"], 41)])
        ])
        XCTAssertFalse(report.sheet.contains("continue"))
        XCTAssertTrue(report.sheet.contains("+ highway=path [0x10e11"))
    }

    func testTheRulesOwnCodeIsNotLayeredOverItself() {
        // Their trunks drawn with the plain code the rule emits and with an extended stroke.
        var seed: Int64 = 0
        let plain = forCode(.line, 0x02, seed: &seed, [(["highway": "trunk"], 40)])
        seed -= 40
        let stroke = forCode(.line, 0x11f14, seed: &seed, [(["highway": "trunk"], 40)])
        let report = derive(["L2": plain, "L11f14": stroke])
        let sheet = report.sheet
        XCTAssertTrue(sheet.contains("[0x11f14"), sheet)
        XCTAssertEqual(
            sheet.components(separatedBy: "+ highway=trunk [0x02").count - 1,
            1,
            "the plain code appears once, as the routable line"
        )
    }
}

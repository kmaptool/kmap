import XCTest

@testable import kmap

final class OldNumberFallbackTests: RuleTestCase {
    private func fitted(_ text: String, in file: String, _ palette: TypSource?) throws -> (text: String, moved: Int) {
        try files.write(text, to: file)
        let moved = try OldNumberFallback(palette: palette).apply(to: files, log: log)
        return (try read(file), moved)
    }

    func testARuleGoesBackUnlessThePalettePaintsItsNumber() throws {
        let allotments = "landuse=allotments [0x5a resolution 21]"
        XCTAssertEqual(
            try fitted(allotments, in: "polygons", palette(polygons: [0x4e])).text,
            "landuse=allotments [0x4e resolution 21]"
        )
        XCTAssertEqual(try fitted(allotments, in: "polygons", nil).text, "landuse=allotments [0x4e resolution 21]")
        let (text, moved) = try fitted(allotments, in: "polygons", palette(polygons: [0x5a]))
        XCTAssertEqual(text, allotments)
        XCTAssertEqual(moved, 0)
    }

    /// A TYP made before grass had a number of its own.
    func testGrassGoesBackToTheNumberOfGrassland() throws {
        let grass = "landuse=meadow | landuse=grass [0x2a resolution 19]"
        for (painted, number) in [([0x55], "0x55"), ([], "0x55"), ([0x2a], "0x2a"), ([0x2a, 0x55], "0x2a")] {
            XCTAssertEqual(
                try fitted(grass, in: "polygons", palette(polygons: painted)).text,
                "landuse=meadow | landuse=grass [\(number) resolution 19]"
            )
        }
    }

    func testARuleAimedByHandKeepsItsNumber() throws {
        let aimed = "landuse=x [0x5a resolution 21]  \(RuleReassignment.mark)0x10"
        XCTAssertEqual(
            try fitted("landuse=allotments [0x5a resolution 21]\n\(aimed)", in: "polygons", nil).text,
            "landuse=allotments [0x4e resolution 21]\n\(aimed)"
        )
    }

    func testARuleOfASheetKeepsItsNumber() throws {
        let rule = "natural=meadow [0x1f resolution 21]  \(RuleReassignment.sheetMark)"
        let (text, moved) = try fitted(rule, in: "polygons", palette(polygons: [0x4e]))
        XCTAssertEqual(text, rule)
        XCTAssertEqual(moved, 0)
    }

    func testEveryRuleThatChangedIsCounted() throws {
        let rules = "a=b [0x5a resolution 21]\na=c [0x5a resolution 21]\nd=e [0x1b resolution 21]"
        XCTAssertEqual(try fitted(rules, in: "polygons", palette(polygons: [0x4e])).moved, 3)
    }

    func testALayerThatIsNewGoes() throws {
        let track = "highway=track [0x0a resolution 22]"
        let (text, moved) = try fitted(
            "building=* & building!=no [0x2f resolution 24 continue]\n\(track)",
            in: "lines",
            palette(lines: [0x0a])
        )
        XCTAssertEqual(text, track)
        XCTAssertEqual(moved, 1)
    }

    /// Unpainted too, it is left to `FerrataAsPath`.
    func testAGradeGoesToTheNumberOfTheViaFerrata() throws {
        XCTAssertEqual(
            try fitted("highway=via_ferrata & a ~ '3' [0x3a resolution 22]", in: "lines", palette(lines: [0x2b])).text,
            "highway=via_ferrata & a ~ '3' [0x37 resolution 22]"
        )
    }
}

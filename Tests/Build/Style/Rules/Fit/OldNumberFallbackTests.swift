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

    func testARuleAimedByHandKeepsItsNumber() throws {
        let aimed = "landuse=x [0x5a resolution 21]  \(RuleReassignment.mark)0x10"
        XCTAssertEqual(
            try fitted("landuse=allotments [0x5a resolution 21]\n\(aimed)", in: "polygons", nil).text,
            "landuse=allotments [0x4e resolution 21]\n\(aimed)"
        )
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

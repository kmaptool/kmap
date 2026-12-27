import XCTest

@testable import kmap

final class FerrataAsPathTests: RuleTestCase {
    private let road = "{set vehicle=no} "

    private func fitted(_ fit: FerrataAsPath, _ text: String) throws -> String {
        try files.write(text, to: "lines")
        try fit.apply(to: files)
        return try read("lines")
    }

    func testAnUnpaintedLineGoesAndItsRoadIsAPath() throws {
        let own = try XCTUnwrap(
            StyleAssets.iconRedirects.components(separatedBy: "\n").first {
                $0.hasPrefix("+ highway=via_ferrata [0x37 ")
            }
        ).dropFirst(2)
        let graded = try run(FerrataGradePass(), on: "highway=path [0x0e resolution 22]\n\(own)\n", in: "lines")
        let text = try fitted(FerrataAsPath(painted: [0x3a]), graded)
        XCTAssertEqual(
            text.components(separatedBy: "\n").compactMap { RuleText.code(of: $0) },
            [0x0e, 0x0e, 0x0e, 0x3a, 0x0e, 0x0e, 0x0e, 0x0e]
        )
        XCTAssertEqual(text.components(separatedBy: " continue]").count, 2, "only the painted grade goes on")
        XCTAssertEqual(text.components(separatedBy: FerrataRules.ownTwin).count, 2)
    }

    /// It keeps its picture, which would show under the line.
    func testAfterTheTwinsOnlyTheLineOfATwinnedRoadStays() throws {
        let text = try fitted(
            FerrataAsPath(twinned: [0x16]),
            """
            highway=via_ferrata & via_ferrata_scale ~ '3[+-]?' & kmap:own_twin!=yes \(road)[0x16 road_class=0 continue]
            highway=via_ferrata & via_ferrata_scale ~ '3[+-]?' [0x3a resolution 22]
            highway=via_ferrata & kmap:own_twin!=yes \(road)[0x0e road_class=0 continue]
            highway=via_ferrata [0x37 resolution 22]
            """
        )
        XCTAssertTrue(text.contains("[0x3a resolution 22]"))
        XCTAssertTrue(text.hasSuffix("\nhighway=via_ferrata \(road)[0x0e road_class=0]"), text)
    }

    func testALineAimedByHandOrWithoutARoadIsLeftAlone() throws {
        for text in [
            "highway=via_ferrata & kmap:own_twin!=yes [0x0e road_class=0 continue]\n"
                + "highway=via_ferrata [0x37 resolution 22]  # kmap: was 0x2b",
            "highway=via_ferrata & kmap:own_twin!=yes [0x0e road_class=0 continue]\n"
                + "highway=via_ferrata [0x37 resolution 22]  # kmap: by the sheet",
            "highway=via_ferrata [0x37 resolution 22]"
        ] { XCTAssertEqual(try fitted(FerrataAsPath(), text), text) }
    }
}

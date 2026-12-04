import XCTest

@testable import kmap

final class WoodlandPassesTests: RuleTestCase {
    private let wood = "landuse=forest | landuse=wood [0x50 resolution 20]"
    private let scrub = "natural=scrub [0x4f resolution 20]"

    func testWoodsAndScrubAreDrawnFromEighteen() throws {
        try files.write(
            "\(wood)\nnatural=wood [0x50 resolution 20]\n\(scrub)\nnatural=sand [0x53 resolution 20]",
            to: "polygons"
        )
        try WoodlandZoomPass().apply(to: files, log: log)
        XCTAssertEqual(
            try read("polygons").allMatches("resolution [0-9]+"),
            ["resolution 18", "resolution 18", "resolution 18", "resolution 20"]
        )
        XCTAssertEqual(warnings, [])
        try WoodlandZoomPass().apply(to: files, log: log)
        XCTAssertEqual(warnings.count, 1, "no such rule")
    }

    func testAWoodLaysItsFloorThenIsDrawnByItsKind() throws {
        for words in [english, russian] {
            let rules = try run(ForestKindPass(words: words), on: "a=b\n\(wood)", in: "polygons")
                .components(separatedBy: "\n").filter { !$0.hasPrefix("#") && !$0.isEmpty }
            XCTAssertEqual(
                rules,
                ["a=b", "\(ForestRules.wood) [0x59 resolution 18 continue]"]
                    + ForestRules(words: words).lines(resolution: 18) + [wood]
            )
            XCTAssertEqual(hasCyrillic(rules.joined()), words.cyrillic)
        }
    }

    func testEachKindHasARuleForANamedAndAnUnnamedWood() {
        let lines = ForestRules(words: english).lines(resolution: 20)
        XCTAssertEqual(lines.count, 6)
        for (kind, type) in [("needleleaved", "0x57"), ("broadleaved", "0x58"), ("mixed", "0x50")] {
            let own = lines.filter { $0.contains("leaf_type=\(kind) ") }
            XCTAssertEqual(own.count, 2)
            XCTAssertTrue(own[0].contains("& name=* { name '${name} ("), "the named first")
            XCTAssertTrue(own.allSatisfy { $0.hasSuffix(" [\(type) resolution 20]") })
        }
    }

    func testScrubLaysItsFloorRightAheadOfItsRule() throws {
        let rules = try run(ScrubFloorPass(), on: "a=b\n\(scrub)", in: "polygons").split(separator: "\n").map(
            String.init
        )
        XCTAssertEqual(rules.suffix(2), ["natural=scrub [0x5b resolution 18 continue]", scrub])
    }

    func testAMissingStockRuleIsSaid() throws {
        _ = try run(ForestKindPass(words: english), on: "a=b", in: "polygons")
        _ = try run(ScrubFloorPass(), on: "a=b", in: "polygons")
        XCTAssertEqual(warnings.count, 2)
    }
}

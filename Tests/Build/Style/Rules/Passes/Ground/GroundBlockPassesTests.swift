import XCTest

@testable import kmap

final class GroundBlockPassesTests: RuleTestCase {
    private let stock = "a=b [0x01]\n<finalize>\n"
    /// A receiver routes on these, whatever the style says.
    private let routable = Set(0x01...0x13).union([0x16, 0x1a, 0x1b, 0x2c, 0x2d, 0x2e, 0x2f])

    private func added(_ pass: any RulePass, to file: String) throws -> [String] {
        let rules = try run(pass, on: stock, in: file)
        XCTAssertTrue(rules.hasPrefix("a=b [0x01]") && rules.hasSuffix("\n<finalize>\n"), rules)
        return rules.components(separatedBy: "\n").filter { $0.contains("[0x") && !$0.hasPrefix("#") }.dropFirst().map {
            $0
        }
    }

    func testLandIsDrawnOnEveryLevelOfATile() throws {
        XCTAssertEqual(try added(LandPass(), to: "polygons"), ["natural=land [\(LandPass.type) resolution 17]"])
    }

    func testGroundCoverIsAFillAndALoneBoulderAnIcon() throws {
        try files.write(stock, to: "points")
        XCTAssertEqual(
            try added(GroundCoverPass(), to: "polygons"),
            [
                "natural=grassland [0x55 resolution 18]",
                "natural=bare_rock | natural=rock & area=yes | natural=stone [0x56 resolution 18]",
                "natural=scree | natural=shingle [0x54 resolution 18]"
            ]
        )
        XCTAssertTrue(try read("points").contains("\nnatural=stone [0x6614 resolution 24]\n"))
    }

    func testLandformsAndCliffsAreOnNumbersNothingRoutesOn() throws {
        let rules = try added(LandformPass(), to: "lines") + added(CliffPass(), to: "lines")
        XCTAssertEqual(rules.count, 4)
        for rule in rules { XCTAssertFalse(routable.contains(try XCTUnwrap(RuleText.code(of: rule))), rule) }
    }

    func testTheRimOfANamedPlateauIsDrawnAndItsMembersAreMarked() throws {
        try files.write("type=route {}\n", to: "relations")
        let rim = try added(PlateauRimPass(), to: "lines")
        XCTAssertEqual(rim.count, 1)
        XCTAssertTrue(rim[0].hasPrefix("(kmap:fell_edge=yes | (natural=fell & name=*)) & highway!=*"))
        XCTAssertTrue(rim[0].hasSuffix("[0x12 resolution 21 continue with_actions]"), "the fill is still drawn")
        XCTAssertTrue(try read("relations").contains("{ apply { set kmap:fell_edge=yes } }"))
    }
}

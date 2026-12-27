import XCTest

@testable import kmap

final class ClaimedBuildingPassTests: RuleTestCase {
    private let polygons = """
        # a comment naming leisure=park [0x17]
        amenity=parking & area!=no [0x05 resolution 22]
        leisure=garden & garden:type=* & access=yes [0x17 resolution 22]
        shop=* & shop!=no {add name='${shop}'} [0x08 resolution 22]
        historic=castle | tourism=museum [0x22 resolution 21]
        natural=water & mkgmap:mp_created=true [0x3c resolution 20 continue]
        landuse=forest [0x50 resolution 18]
        building=* & building!=no [0x13 resolution 24]
        man_made=pier [0x25 resolution 22]
        """

    /// Not those of a comment, of a rule that goes on, or of one below.
    func testTheLayerNamesEveryKeyARuleAboveTheStockOneDrawsBy() throws {
        XCTAssertEqual(
            ClaimedBuildingPass.rule(for: polygons),
            "building=* & building!=no & (amenity=* | historic=* | landuse=* | leisure=* | shop=* | tourism=*)"
                + " [0x36 resolution 24 continue]"
        )
        XCTAssertEqual(ClaimedBuildingPass.claimingKeys(in: files), [], "no rules")
        let rules = try run(ClaimedBuildingPass(), on: polygons, in: "polygons")
        XCTAssertTrue(rules.hasSuffix("\n" + polygons), "ahead of every rule")
        XCTAssertEqual(
            ClaimedBuildingPass.claimingKeys(in: files),
            ["amenity", "historic", "landuse", "leisure", "shop", "tourism"]
        )
    }

    func testAStyleWithoutTheStockRuleIsSaidAndLeftAlone() throws {
        let rules = "amenity=parking [0x05 resolution 22]\n"
        XCTAssertNil(ClaimedBuildingPass.rule(for: rules))
        XCTAssertEqual(try run(ClaimedBuildingPass(), on: rules, in: "polygons"), rules)
        XCTAssertEqual(warnings.count, 1)
    }

    func testTheLayerStaysOnlyWhereThePalettePaintsIt() throws {
        for (code, stays) in [(0x13, false), (ClaimedBuildingPass.code, true)] {
            _ = try run(ClaimedBuildingPass(), on: polygons, in: "polygons")
            try OldNumberFallback(palette: palette(polygons: [code])).apply(to: files, log: log)
            XCTAssertEqual(try read("polygons").contains("[0x36 resolution 24 continue]"), stays)
            XCTAssertTrue(try read("polygons").hasSuffix(polygons))
        }
    }
}

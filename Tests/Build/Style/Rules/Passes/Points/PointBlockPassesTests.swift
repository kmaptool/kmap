import XCTest

@testable import kmap

final class PointBlockPassesTests: RuleTestCase {
    private let stock = "a=b [0x01]\n<finalize>\n"

    func testAnAreaOtherThanAVenueLeavesNoPointAndThisComesFirst() throws {
        let rules = try run(AreaPOIPass(), on: stock, in: "points")
        XCTAssertTrue(rules.hasPrefix("# --- kmap: icons for things mapped as an outline") && rules.hasSuffix(stock))
        XCTAssertTrue(rules.contains("mkgmap:area2poi=true & kmap:dup_venue=yes { deletealltags }"))
        XCTAssertTrue(
            rules.contains(
                "mkgmap:area2poi=true & amenity!=* & shop!=* & tourism!=* & office!=* & healthcare!=* { deletealltags }"
            )
        )
    }

    func testAParkingIsLabelledBeforeTheStockRuleDrawsIt() throws {
        let rules = try run(ParkingPass(words: english), on: stock, in: "points")
        XCTAssertTrue(rules.hasSuffix(stock))
        XCTAssertTrue(rules.contains("amenity=parking & access=customers & name=* { name '${name} ("))
        for line in rules.components(separatedBy: "\n") where line.hasPrefix("amenity=") {
            XCTAssertFalse(line.contains("[0x"), line)
        }
        XCTAssertTrue(rules.contains("highway=rest_area & name=* { name '${name}' } [0x2f0b resolution 24]"))
        XCTAssertTrue(hasCyrillic(try run(ParkingPass(words: russian), on: stock, in: "points")))
    }

    func testFordsSheltersAndPassesAreDrawnAheadOfFinalize() throws {
        let rules = try run(TerrainPOIPass(words: english), on: stock, in: "points")
        XCTAssertTrue(rules.hasPrefix("a=b [0x01]") && rules.hasSuffix("\n<finalize>\n"))
        for rule in [
            "ford=yes | ford=stream { name '${name|def:", "mountain_pass=yes | natural=saddle { name '${name|def:",
            "amenity=shelter & shelter_type=public_transport { delete amenity }",
            "amenity=shelter & shelter_type=lean_to & name=* { name '${name} (", "amenity=shelter { name '${name|def:"
        ] { XCTAssertTrue(rules.contains(rule), rule) }
        XCTAssertLessThan(
            try XCTUnwrap(rules.range(of: "shelter_type=sun_shelter")).lowerBound,
            try XCTUnwrap(rules.range(of: "amenity=shelter { name")).lowerBound
        )
    }
}

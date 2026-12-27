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

    /// Above the rule for areas, which keeps one with any of the keys.
    func testAPlaceIsNotWhatItSaysItIsNot() throws {
        for file in ["points", "polygons"] {
            let rules = try run(AbsentKindPass(), on: stock, in: file)
            XCTAssertTrue(rules.hasPrefix("# --- kmap: kinds that a place is not") && rules.hasSuffix(stock))
            for key in ["amenity", "healthcare", "man_made", "office", "shop", "tourism"] {
                XCTAssertTrue(rules.contains("\n\(key)=no { delete \(key) }"), key)
            }
        }
    }

    /// First, as a drawn object goes to the search at once.
    func testAMovedNumberIsNotInTheSearchOfNumbers() throws {
        for file in RuleFiles.drawing {
            let rules = try run(MovedNumberPass(), on: stock, in: file)
            XCTAssertTrue(rules.hasPrefix("# --- kmap: house numbers of repeated venues") && rules.hasSuffix(stock))
            let rule = try XCTUnwrap(
                rules.components(separatedBy: "\n").first { $0.hasPrefix("kmap:moved_number=yes") }
            )
            XCTAssertTrue(rule.hasSuffix(" { set mkgmap:numbers=false }"))
            XCTAssertEqual(rule.contains("!="), file == "lines", file)
        }
    }

    /// A square would lose the houses on it.
    func testNoRoadIsTakenOutOfTheSearchOfNumbers() throws {
        let rule = try XCTUnwrap(
            try run(MovedNumberPass(), on: stock, in: "lines").components(separatedBy: "\n")
                .first { $0.hasPrefix("kmap:moved_number=yes") }
        )
        // "highway!=*" spares "highway=", and "man_made!=pier" that alone.
        let spared = rule.prefix { $0 != "{" }.components(separatedBy: CharacterSet(charactersIn: " &*"))
            .filter { $0.contains("!=") }.map { $0.replacingOccurrences(of: "!=", with: "=") }
        let lines = try String(
            contentsOf: RealBaseStyle.preparedDirectory().appendingPathComponent("lines"),
            encoding: .utf8
        )
        // Ferries have no numbers in the stock rules, and no venue is a repair.
        let roads = lines.replacing("\n    ", with: " ").split(separator: "\n").filter {
            !$0.hasPrefix("#") && !$0.hasPrefix("route=ferry") && !$0.hasPrefix(KmapTag.repair)
                && $0.contains("road_class=")
        }
        XCTAssertGreaterThan(roads.count, 10)
        let left = roads.filter { road in
            let condition = road.prefix { $0 != "{" && $0 != "[" }
            return !spared.contains(where: condition.contains)
        }
        XCTAssertEqual(left.map(String.init), [])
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

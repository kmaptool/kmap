import XCTest

@testable import kmap

final class FoundPassesTests: RuleTestCase {
    private func drawing(_ text: String) -> [String] {
        text.components(separatedBy: "\n").filter { RuleText.code(of: $0) != nil }
    }

    /// Any TYP paints the numbers in use already.
    func testEveryNumberIsOneTheStyleDrawsTheKindWith() throws {
        let known: [Int: String] = [
            0x6411: "mast and tower", 0x6415: "lighthouse", 0x0b00: "hamlet", 0x3003: "town hall",
            0x2f09: "marina and ferry pier", 0x2c08: "sports pitch", 0x2c02: "museum and ruin",
            0x18: "stream", 0x26: "stream that runs dry", 0x17: "fence, wall, breakwater, park",
            0x25: "pedestrian area", 0x0e: "runway", 0x0c: "industry", 0x05: "car park", 0x4f: "scrub"
        ]
        let rules = [
            try run(FoundPointPass(), on: "", in: "points"), try run(FoundLinePass(), on: "", in: "lines"),
            try run(FoundPolygonPass(), on: "", in: "polygons")
        ].flatMap(drawing)
        XCTAssertGreaterThan(rules.count, 25)
        for rule in rules { XCTAssertNotNil(known[try XCTUnwrap(RuleText.code(of: rule))], rule) }
    }

    func testNoLineIsOnANumberAReceiverRoutesOn() throws {
        let routable = Set(0x01...0x13).union([0x16, 0x1a, 0x1b, 0x2c, 0x2d, 0x2e, 0x2f])
        for rule in drawing(try run(FoundLinePass(), on: "", in: "lines")) {
            XCTAssertFalse(routable.contains(try XCTUnwrap(RuleText.code(of: rule))), rule)
        }
    }

    /// Places are not offered.
    func testEveryPointCanBeHiddenOnItsOwn() throws {
        for rule in drawing(try run(FoundPointPass(), on: "", in: "points")) where !rule.hasPrefix("place=") {
            XCTAssertNotNil(HideableGenerator.rule(from: rule), rule)
        }
    }

    /// The first match wins.
    func testAnAreaGoesAheadOfTheRuleForEveryValueOfItsKey() throws {
        let stock = """
            leisure=park [0x17 resolution 20]
            building=* & building!=no [0x13 resolution 24]
            tourism=* & area!=no & waterway!=* {add name='${tourism|subst:"_=> "}'} [0x21 resolution 24]

            # man_made can be used on areas or lines
            man_made=* & area!=no {add name='${man_made|subst:"_=> "}'} [0x24 resolution 24]

            <finalize>

            """
        let text = try run(FoundPolygonPass(), on: stock, in: "polygons")
        let order = [
            "leisure=park [0x17", "building=* & building!=no", "tourism=picnic_site [0x17", "tourism=* & area!=no",
            "man_made=pier [0x25", "man_made=breakwater [0x25", "# man_made can be used", "man_made=* & area!=no",
            "aeroway=apron [0x0e", "<finalize>"
        ]
        let at = try order.map { try XCTUnwrap(text.range(of: $0), $0).lowerBound }
        XCTAssertEqual(at, at.sorted())
    }

    func testADitchIsNotDrawnAsAStreamThatRunsDryUnlessItDoes() throws {
        let stock = "waterway=stream | waterway=drain [0x18 resolution 22]\nwaterway=* [0x26 resolution 24]\n"
        let text = try run(FoundLinePass(), on: stock, in: "lines")
        let at = try ["waterway=ditch & intermittent=yes [0x26", "waterway=ditch [0x18", "waterway=* [0x26"]
            .map { try XCTUnwrap(text.range(of: $0), $0).lowerBound }
        XCTAssertEqual(at, at.sorted())
    }
}

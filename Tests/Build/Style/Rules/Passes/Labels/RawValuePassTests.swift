import XCTest

@testable import kmap

final class RawValuePassTests: RuleTestCase {
    func testTheRawValueOfATagIsTheLastResort() throws {
        let rules = """
            shop=* & name!=* {set name='${shop|subst:"_=> "}'}
            tourism=hotel {name 'Hotel ${name}'} [0x01]
            waterway=weir | waterway=dam
                {add name='${waterway|subst:"_=> "}'} [0x02]
            highway=raceway {add name='${highway}'} [0x03]
            amenity=embassy {set name='${country} ${name|def:Embassy}'} [0x04]
            """
        let text = try run(
            RawValuePass(),
            on: rules + "\n<finalize>\nname=* {name '${name}'}\nshop=* { name 'Shop' }",
            in: "points"
        )
        let lines = text.components(separatedBy: "\n")
        XCTAssertEqual(
            lines.filter { $0.contains("{ set kmap:raw=") },
            [
                "(shop=* & name!=*) & name!=* { set kmap:raw='${shop|subst:\"_=> \"}' }",
                "(waterway=weir | waterway=dam) & name!=* { set kmap:raw='${waterway|subst:\"_=> \"}' }",
                "(highway=raceway) & name!=* { set kmap:raw='${highway}' }"
            ]
        )
        XCTAssertEqual(lines.filter { rules.contains($0) && !$0.isEmpty }, rules.components(separatedBy: "\n"))
        let raised = try XCTUnwrap(lines.firstIndex { $0.hasPrefix("(waterway=") })
        XCTAssertTrue(lines[raised + 1].hasPrefix("waterway=weir"))
        let places = try [
            "kmap:raw=* { delete name }", "name=* {name '${name}'}", "shop=* { name 'Shop' }",
            "kmap:raw=* { name '${kmap:raw}' }"
        ].map { try XCTUnwrap(lines.firstIndex(of: $0), $0) }
        XCTAssertEqual(places, places.sorted())
    }

    /// Or an unnamed school with a fence would be a "fence".
    func testTheValueGoesWithTheRuleThatGoesOn() throws {
        let fence = "barrier=fence {add name='${barrier}'} [0x17 resolution 24 continue]"
        let kept = "barrier=wall {add name='${barrier}'} [0x17 resolution 24 continue with_actions]"
        let lines = try run(RawValuePass(), on: fence + "\n" + kept + "\n", in: "lines").components(separatedBy: "\n")
        let at = try XCTUnwrap(lines.firstIndex(of: fence))
        XCTAssertEqual(lines[at + 1], "kmap:raw=* { delete kmap:raw }")
        XCTAssertEqual(lines.count { $0.contains("delete kmap:raw") }, 1)
    }

    /// As a sheet writes a cafe with 2 icons.
    func testARuleOver2LinesStaysWhole() throws {
        let condition = "amenity=restaurant {add name='${cuisine}'}"
        let rules = [condition, "    [0x01 resolution 24 continue]", condition, "    [0x02 resolution 24]"]
        let lines = try run(RawValuePass(), on: rules.joined(separator: "\n") + "\n", in: "points")
            .components(separatedBy: "\n")
        let raw = "(amenity=restaurant) & name!=* { set kmap:raw='${cuisine}' }"
        XCTAssertEqual(
            Array(lines.prefix(7)),
            [raw] + rules.prefix(2) + ["kmap:raw=* { delete kmap:raw }", raw] + rules.suffix(2)
        )
    }

    func testAFileWithoutRawValuesStays() throws {
        XCTAssertEqual(try run(RawValuePass(), on: "shop=* [0x01]", in: "points"), "shop=* [0x01]")
    }
}

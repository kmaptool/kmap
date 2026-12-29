import XCTest

@testable import kmap

final class LeftOutAlternativesTests: PortTestCase {
    func testTheAlternativesLeftOutGoAboveTheRule() throws {
        let rule = "(amenity=cafe | amenity=bar) & name=* {name 'x'} [0x2a00 resolution 22]"
        let objects = [
            (["amenity": "cafe", "name": "a"], GroundCount.of(9)), (["amenity": "bar", "name": "a"], .of(absent: 9))
        ]
        let hidden = "+ (amenity=bar) & name=* {name 'x'} [0x2a00 resolution 25]"
        XCTAssertEqual(try added(to: [], rule, objects), ["@@ points", "- " + rule, hidden, "+ " + rule])
        XCTAssertEqual(
            try added(to: ["@@ lines", "- " + rule, "+ a", "@@ points", "- " + rule, "+ b"], rule, objects),
            ["@@ lines", "- " + rule, "+ a", "@@ points", "- " + rule, hidden, "+ b"]
        )
    }

    func testTheKindsOfAFamilyAreQuoted() throws {
        XCTAssertEqual(
            try added(
                to: [],
                "shop=* & name=*\n    [0x2e00 resolution 24]",
                [
                    (["shop": "toys", "name": "a"], .of(9)), (["shop": "tea", "name": "a"], .of(absent: 3)),
                    (["shop": "a b", "name": "a"], .of(absent: 3))
                ]
            ),
            [
                "@@ points", "- shop=* & name=*", "-     [0x2e00 resolution 24]",
                "+ (shop=\"a b\" | shop=tea) & name=*", "+     [0x2e00 resolution 25]", "+ shop=* & name=*",
                "+     [0x2e00 resolution 24]"
            ]
        )
    }

    func testARuleHiddenWholeStays() throws {
        let bar = [(["amenity": "bar"], GroundCount.of(absent: 9))]
        XCTAssertEqual(try added(to: [], "amenity=cafe | amenity=bar [0x2a00 resolution 22]", bar), [])
    }

    /// The rules after it are read too, so it is narrowed itself. What its actions do is still done.
    func testARuleThatGoesOnIsNarrowed() throws {
        let objects = [(["amenity": "bar"], GroundCount.of(absent: 9)), (["amenity": "cafe"], .of(9))]
        let plain = "amenity=cafe | amenity=bar [0x2a00 resolution 22 continue]"
        XCTAssertEqual(
            try added(to: [], plain, objects),
            ["@@ points", "- " + plain, "+ (amenity=cafe) [0x2a00 resolution 22 continue]"]
        )
        let acting = "(amenity=cafe | amenity=bar) {set a=b} [0x2a00 resolution 22 continue with_actions]"
        XCTAssertEqual(
            try added(to: [], acting, objects),
            [
                "@@ points", "- " + acting, "+ (amenity=bar) {set a=b} [0x2a00 resolution 25 continue with_actions]",
                "+ (amenity=cafe) {set a=b} [0x2a00 resolution 22 continue with_actions]"
            ]
        )
        let split = [
            "@@ points", "- " + plain, "+ (amenity=bar) [0x2a01 resolution 22 continue]",
            "+ (amenity=cafe) [0x2a02 resolution 22 continue]", "@@ points"
        ]
        XCTAssertEqual(
            try added(to: split, plain, objects),
            ["@@ points", "- " + plain, "+ (amenity=cafe) [0x2a02 resolution 22 continue]", "@@ points"]
        )
        let hidden = ["@@ points", "- " + plain, "+ amenity=cafe | amenity=bar [0x2a00 resolution 25 continue]"]
        XCTAssertEqual(try added(to: hidden, plain, objects), hidden)
    }

    /// mkgmap makes no area of a way that a rule for lines ends.
    func testAClosedWayGoesOnToTheRulesForAreas() throws {
        let rule = "barrier=wall | barrier=fence [0x17 resolution 24]"
        let folder = try folder(lines: rule + "\n")
        let undrawn = UndrawnRules(
            rules: .of([(["barrier": "wall"], .of(9)), (["barrier": "fence"], .of(absent: 9))], .line, in: folder)
        )
        XCTAssertEqual(
            LeftOutAlternatives(rules: DefaultRuleBookReader.book(from: folder), undrawn: undrawn).added(to: []),
            [
                "@@ lines", "- " + rule, "+ (barrier=fence) & is_closed()=false [0x17 resolution 25]",
                "+ (barrier=wall) [0x17 resolution 24]"
            ]
        )
    }

    private func added(
        to sheet: [String],
        _ rule: String,
        _ objects: [([String: String], GroundCount)]
    ) throws -> [String] {
        let folder = try folder(points: rule + "\n")
        return LeftOutAlternatives(
            rules: DefaultRuleBookReader.book(from: folder),
            undrawn: UndrawnRules(rules: .of(objects, .point, in: folder))
        ).added(to: sheet)
    }
}

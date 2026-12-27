import XCTest

@testable import kmap

final class PaletteFilterTests: RuleTestCase {
    private func filtered(
        _ text: String,
        in file: String = "polygons",
        _ palette: TypSource? = nil,
        chosen: [MapElementKind: Set<Int>] = [:]
    ) throws -> (text: String, quieted: Int, left: [MapElementKind: Set<Int>]) {
        try files.write(text, to: file)
        let palette = palette ?? self.palette(points: [0x2c04], lines: [0x18], polygons: [0x50])
        let result = try PaletteFilter(palette: palette, chosen: chosen).apply(to: files, log: log)
        return (try read(file), result.quieted, result.left.filter { !$0.value.isEmpty })
    }

    /// Without the rule another below would draw the object.
    func testAnUnpaintedRuleKeepsItsConditionAndDeletesItsTag() throws {
        let (text, quieted, left) = try filtered(
            "landuse=forest [0x50 resolution 20]\nlanduse=quarry [0x0c resolution 20]"
        )
        XCTAssertEqual(text, "landuse=forest [0x50 resolution 20]\nlanduse=quarry {delete landuse}")
        XCTAssertEqual(quieted, 1)
        XCTAssertEqual(left, [:])
        XCTAssertEqual(log.snapshot().count, 1)
    }

    func testTheDeletesJoinTheActionsOfARuleOverSeveralLines() throws {
        XCTAssertEqual(
            try filtered("# a note\na=b &\n    c=d\n    {name '${x}'} [0x0c resolution 20]\n").text,
            "# a note\na=b &\n    c=d\n    {name '${x}'; delete a; delete c}\n"
        )
    }

    func testARuleOfActionsAloneIsNoPartOfTheNext() throws {
        let hidden = HiddenRule.text(hiding: "power=generator [0x6411 resolution 24]")
        for above in [hidden, "power=line {set a='${b}'}", "power=line &\n    b=c {set a=b}"] {
            XCTAssertEqual(
                try filtered(above + "\nman_made=water_tower [0x23 resolution 24]").text,
                above + "\nman_made=water_tower {delete man_made}"
            )
        }
    }

    func testATypeOrMoreActionsGoOnFromTheLineAbove() throws {
        XCTAssertEqual(
            try filtered("a=b {name 'x'}  # a note\n[0x23 resolution 24]").text,
            "a=b {name 'x'}  # a note\n {delete a}"
        )
        XCTAssertEqual(
            try filtered("a=${b}\n    & c=d [0x23 resolution 24]").text,
            "a=${b}\n    & c=d {delete a; delete c}"
        )
        XCTAssertEqual(
            try filtered("(a=${b}\n    ) & c=d [0x23 resolution 24]").text,
            "(a=${b}\n    ) & c=d {delete a; delete c}"
        )
    }

    func testARuleThatCannotBeSilencedIsHandedBack() throws {
        for rule in [
            "amenity=* & area!=no {add name='x'} [0x23 resolution 24]", "a=b & c~'d.*' [0x23]", "a=b | c=d [0x23]",
            "a=1 & b=1 & c=1 & d=1 [0x23]"
        ] {
            let (text, quieted, left) = try filtered(rule)
            XCTAssertEqual(text, rule)
            XCTAssertEqual(quieted, 0)
            XCTAssertEqual(left, [.polygon: [0x23]])
        }
    }

    /// Among lines another rule can route by the key.
    func testAlternativesOfOneKeyAreSilencedButNotAmongLines() throws {
        let rule = "highway=raceway | highway=gallop [0x30 resolution 23]"
        XCTAssertEqual(try filtered(rule).text, "highway=raceway | highway=gallop {delete highway}")
        XCTAssertEqual(try filtered(rule, in: "lines").text, rule)
        // A receiver draws a road whatever else has its number.
        let road = "highway=track [0x0a road_class=0 resolution 22]\nleisure=track & area!=yes [0x0a resolution 22]\n"
        XCTAssertEqual(try filtered(road + rule, in: "lines").left, [.line: [0x30]])
    }

    func testALayerLosesItsTypeAndKeepsItsActions() throws {
        let forest = "landuse=forest [0x50 resolution 20]"
        XCTAssertEqual(try filtered("landuse=forest [0x2f resolution 24 continue]\n" + forest).text, forest)
        XCTAssertEqual(
            try filtered(
                "a=b {name '${name}'; set kmap:zone_edge=yes} [0x19 resolution 18 continue with_actions]\n" + forest
            )
            .text,
            "a=b {name '${name}'; set kmap:zone_edge=yes}\n" + forest
        )
    }

    /// mkgmap gives the name to a copy: a hotel would be "Wi-Fi", a school "fence".
    func testALayerThatNamesACopyGoesWhole() throws {
        let shop = "shop=* [0x2c04 resolution 24]"
        for layer in [
            "internet_access=wlan {name 'Wi-Fi ${name}'} [0x2f12 resolution 24 continue]",
            "barrier=fence &\n    area=yes {add name='${barrier}'}\n    [0x2f12 resolution 24 continue]"
        ] {
            let (text, quieted, _) = try filtered(layer + "\n" + shop, in: "points")
            XCTAssertEqual(text, shop)
            XCTAssertEqual(quieted, 1)
        }
    }

    func testWhatThePaletteDoesNotDecideStays() throws {
        for (file, rule) in [
            ("points", "kmap:repair=* [0x660b resolution 22]"),
            ("points", "place=village & name=* [0x0c00 resolution 24]"),
            ("lines", "highway=track [0x0a road_class=0 road_speed=1 resolution 22]"), ("lines", "kmap=contour [0x21]"),
            ("lines", "highway=via_ferrata [0x37]"), ("polygons", "natural=sea [0x32 resolution 12]"),
            ("polygons", "natural=land [\(LandPass.type) resolution 17]")
        ] { XCTAssertEqual(try filtered(rule, in: file).text, rule) }
        let quarry = "landuse=quarry [0x0c resolution 20]"
        XCTAssertEqual(try filtered(quarry, chosen: [.polygon: [0x0c]]).text, quarry)
        XCTAssertEqual(try filtered(quarry, palette(lines: [0x18])).text, quarry, "no area is painted at all")
    }
}

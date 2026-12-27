import XCTest

@testable import kmap

final class HiddenRuleTests: XCTestCase {
    /// The rule itself, below those for some values of other tags.
    private func hidden(hiding rule: String, tag: String? = nil) -> String {
        HiddenRule.text(hiding: rule, tag: tag).components(separatedBy: "\n").last ?? ""
    }

    /// The tags that go only with 1 value, as "key=value".
    private func companions(of tag: String, rule: String? = nil) -> [String] {
        let rule = rule ?? tag
        return HiddenRule.text(hiding: "\(rule) [0x2f07 resolution 24]", tag: tag).components(separatedBy: "\n")
            .dropLast().map { line in
                let tag = String(line.dropFirst("(\(rule)) & ".count).prefix { $0 != " " })
                XCTAssertEqual(
                    line,
                    "(\(rule)) & \(tag) {delete \(tag.prefix { $0 != "=" })}  # kmap: hidden"
                )
                return tag
            }
    }

    /// Or a hidden fuel station would come back as a shop, and a hut as a shelter. A named kind of
    /// shop on its node stays.
    func testATagThatTellsMoreOfAPlaceGoesWithItByItsValue() {
        XCTAssertEqual(companions(of: "amenity=fuel"), ["shop=convenience", "shop=yes", "tourism=yes"])
        XCTAssertEqual(companions(of: "tourism=wilderness_hut"), ["amenity=shelter", "shop=yes"])
        XCTAssertEqual(
            companions(of: "man_made=water_well"),
            ["amenity=drinking_water", "natural=spring", "shop=yes", "tourism=yes"]
        )
        XCTAssertEqual(companions(of: "amenity=bus_station").first, "public_transport=platform")
        XCTAssertEqual(companions(of: "shop=bakery"), ["tourism=yes"], "a key that goes whole is not repeated")
    }

    func testAShopStaysWithoutItsWiFi() {
        XCTAssertEqual(companions(of: "internet_access=wlan"), [])
    }

    /// Or a hidden tram stop would come back as a halt.
    func testEveryTagOfTheRuleGoes() {
        XCTAssertEqual(
            companions(of: "highway=bus_stop", rule: "highway=bus_stop | railway=tram_stop").first,
            "railway=tram_stop"
        )
    }

    /// The name of a hidden peak would label the viewpoint beside it.
    func testAHiddenRuleDeletesOnlyItsOwnKeyAndKeepsNoLabel() {
        XCTAssertEqual(
            hidden(
                hiding:
                    "amenity=cafe {delete cuisine} [0x2a0e resolution 24 continue with_actions]",
                tag: "amenity=cafe"
            ),
            "amenity=cafe {delete cuisine; delete amenity; delete healthcare; delete sport}  # kmap: hidden"
        )
        XCTAssertEqual(
            hidden(
                hiding:
                    "amenity=border_control | barrier=border_control [0x3006 resolution 20]",
                tag: "amenity=border_control"
            ),
            "amenity=border_control | barrier=border_control {delete amenity; delete barrier; delete healthcare; delete sport; delete cuisine}  # kmap: hidden"
        )
        XCTAssertEqual(
            hidden(hiding: "leisure=garden & name=* [0x2c06 resolution 24]", tag: "leisure=garden"),
            "leisure=garden & name=* {delete leisure; delete sport; delete cuisine}  # kmap: hidden"
        )
        XCTAssertEqual(
            hidden(
                hiding:
                    "natural=peak {name '${name} ${ele}'; set kmap:peak=yes} [0x6616 resolution 24]",
                tag: "natural=peak"
            ),
            "natural=peak {set kmap:peak=yes; delete natural; delete cuisine}  # kmap: hidden"
        )
        XCTAssertEqual(
            hidden(
                hiding:
                    "amenity=fast_food & cuisine=* {add name='${cuisine|subst:\"_=> \"}'} [0x2a07 resolution 24]",
                tag: "amenity=fast_food"
            ),
            "amenity=fast_food & cuisine=* {delete amenity; delete healthcare; delete sport; delete cuisine}  # kmap: hidden"
        )
    }

    /// Or a hidden pharmacy would come back as a hospital, and a cliff would lose its climbing.
    func testTheTagsThatTellMoreOfAPlaceGoWithIt() {
        for (tag, gone) in [
            ("amenity=pharmacy", "healthcare; delete sport; "), ("leisure=ice_rink", "sport; "),
            ("railway=halt", "public_transport; "), ("natural=cliff", nil)
        ] {
            XCTAssertEqual(
                hidden(hiding: "\(tag) [0x2f07 resolution 24]", tag: tag),
                "\(tag) {delete \(tag.prefix { $0 != "=" }); \(gone.map { "delete \($0)" } ?? "")delete cuisine}"
                    + "  # kmap: hidden"
            )
        }
    }

    func testTheTagsAreThoseOfTheWholeRule() {
        XCTAssertEqual(
            HiddenRule.tags(
                of: ["natural=waterfall | waterway=waterfall [0x6508 resolution 24]"],
                tag: "natural=waterfall"
            ),
            ["natural=waterfall", "waterway=waterfall"]
        )
        // More conditions do not make a tag, and what follows the condition is not one.
        for rule in [
            "amenity=fuel & shop=convenience [0x2e06 resolution 24]",
            "amenity=fuel & (a=b | c=d) [0x2e06 resolution 24]",
            "amenity=fuel {name '${name}' | 'a=b'} [0x2f01 resolution 24]"
        ] {
            XCTAssertEqual(HiddenRule.tags(of: [rule], tag: "amenity=fuel"), ["amenity=fuel"], rule)
        }
    }

    func testARuleWithoutATypeIsCommentedOut() {
        XCTAssertEqual(hidden(hiding: "shop=car {name 'x'}"), "# shop=car {name 'x'}  # kmap: hidden")
    }

    func testOnlyTheStatementsThatSetTheLabelGo() {
        XCTAssertEqual(
            hidden(hiding: "shop=car {set a='x;y'; name '${name}; z'; add b=${c}} [0x2f07 resolution 24]"),
            "shop=car {set a='x;y'; add b=${c}; delete shop; delete healthcare; delete sport; delete cuisine}  # kmap: hidden"
        )
    }

    func testALabelSetByItsTagGoesToo() {
        for action in ["set mkgmap:label:1='x'", "add mkgmap:label:2='x'", "set name='x'", "add name='x'", "name 'x'"] {
            XCTAssertEqual(
                hidden(hiding: "shop=car {\(action)} [0x2f07 resolution 24]"),
                "shop=car {delete shop; delete healthcare; delete sport; delete cuisine}  # kmap: hidden",
                action
            )
        }
    }
}

import XCTest

@testable import kmap

final class HiddenRuleTests: XCTestCase {
    /// A hidden fuel station leaves the shop on its node. The name of a hidden peak would label
    /// the viewpoint beside it.
    func testAHiddenRuleDeletesOnlyItsOwnKeyAndKeepsNoLabel() {
        XCTAssertEqual(
            HiddenRule.text(
                hiding:
                    "amenity=cafe {delete cuisine} [0x2a0e resolution 24 continue with_actions]",
                tag: "amenity=cafe"
            ),
            "amenity=cafe {delete cuisine; delete amenity}  # kmap: hidden"
        )
        XCTAssertEqual(
            HiddenRule.text(
                hiding:
                    "amenity=border_control | barrier=border_control [0x3006 resolution 20]",
                tag: "amenity=border_control"
            ),
            "amenity=border_control | barrier=border_control {delete amenity; delete barrier; delete cuisine}  # kmap: hidden"
        )
        XCTAssertEqual(
            HiddenRule.text(hiding: "leisure=garden & name=* [0x2c06 resolution 24]", tag: "leisure=garden"),
            "leisure=garden & name=* {delete leisure; delete cuisine}  # kmap: hidden"
        )
        XCTAssertEqual(
            HiddenRule.text(
                hiding:
                    "natural=peak {name '${name} ${ele}'; set kmap:peak=yes} [0x6616 resolution 24]",
                tag: "natural=peak"
            ),
            "natural=peak {set kmap:peak=yes; delete natural; delete cuisine}  # kmap: hidden"
        )
        XCTAssertEqual(
            HiddenRule.text(
                hiding:
                    "amenity=fast_food & cuisine=* {add name='${cuisine|subst:\"_=> \"}'} [0x2a07 resolution 24]",
                tag: "amenity=fast_food"
            ),
            "amenity=fast_food & cuisine=* {delete amenity; delete cuisine}  # kmap: hidden"
        )
    }

    func testARuleWithoutATypeIsCommentedOut() {
        XCTAssertEqual(HiddenRule.text(hiding: "shop=car {name 'x'}"), "# shop=car {name 'x'}  # kmap: hidden")
    }

    func testOnlyTheStatementsThatSetTheLabelGo() {
        XCTAssertEqual(
            HiddenRule.text(hiding: "shop=car {set a='x;y'; name '${name}; z'; add b=${c}} [0x2f07 resolution 24]"),
            "shop=car {set a='x;y'; add b=${c}; delete shop; delete cuisine}  # kmap: hidden"
        )
    }

    func testALabelSetByItsTagGoesToo() {
        for action in ["set mkgmap:label:1='x'", "add mkgmap:label:2='x'", "set name='x'", "add name='x'", "name 'x'"] {
            XCTAssertEqual(
                HiddenRule.text(hiding: "shop=car {\(action)} [0x2f07 resolution 24]"),
                "shop=car {delete shop; delete cuisine}  # kmap: hidden",
                action
            )
        }
    }
}

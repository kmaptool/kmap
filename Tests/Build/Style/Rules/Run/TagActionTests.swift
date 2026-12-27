import XCTest

@testable import kmap

final class TagActionTests: XCTestCase {
    func testActionsChangeTheTagsInTheirOrder() {
        for (block, expected) in [
            ("set b=2", ["a": "1", "b": "2"]),
            ("set a=2", ["a": "2"]),
            ("add a=2; add b='x;y'", ["a": "1", "b": "x;y"]),
            ("set b='${c}' | '${a}-${a}' | z", ["a": "1", "b": "1-1"]),
            ("set b='${c}'", ["a": "1"]),
            ("set b='${c|def:none|subst:x=>y}'", ["a": "1", "b": "none"]),
            ("set b=$(a)", ["a": "1", "b": "1"]),
            ("set b = 2 ; delete a", ["b": "2"]),
            ("delete c", ["a": "1"]),
            ("name '${a}' | 'x'; addlabel 'y'; apply {set z=1}", ["a": "1"])
        ] {
            var tags = ["a": "1"]
            for action in TagAction.read(block) { _ = action.apply(to: &tags) }
            XCTAssertEqual(tags, expected, block)
        }
    }

    func testOnlyAChangedKeyIsTold() {
        var tags = ["a": "1"]
        XCTAssertEqual(
            TagAction.read("set a=1; add a=2; set b=1; delete b; delete b").map { $0.apply(to: &tags) },
            [
                nil, nil, "b", "b", nil
            ]
        )
        XCTAssertEqual(TagAction.read("set a=1; add b=2; delete c").compactMap(\.made), ["a", "b"])
    }
}

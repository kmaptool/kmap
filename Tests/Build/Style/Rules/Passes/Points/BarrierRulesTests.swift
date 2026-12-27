import XCTest

@testable import kmap

final class BarrierRulesTests: RuleTestCase {
    private let stock = """
        barrier=bollard | barrier=bus_trap | barrier=gate | barrier=block | barrier=cycle_barrier |
            barrier=stile | barrier=kissing_gate | barrier=lift_gate | barrier=swing_gate
            {add name='${barrier|subst:"_=> "}'} [0x3200 resolution 24]
        """

    func testTheSplitHasARuleForEachGroupInEachContext() throws {
        let rules = try run(BarrierSplitPass(), on: "a=b\n\(stock)\nc=d", in: "points").components(separatedBy: "\n")
        XCTAssertEqual(rules.count, 3 + 2 * BarrierRules.groups.count * BarrierRules.contexts.count)
        XCTAssertEqual(rules[1], BarrierRules.note)
        XCTAssertTrue(rules.contains("(barrier=lift_gate) & kmap:on=path"))
        XCTAssertTrue(rules.contains("(barrier=lift_gate) & kmap:on!=path & kmap:on!=minor & kmap:on!=fence"))
        XCTAssertTrue(rules.contains("    {add name='${barrier|subst:\"_=> \"}'} [0x3201 resolution 24]"))
    }

    func testTheGroupsAreTheBarriersOfTheStockRule() {
        func barriers(_ text: String) -> [String] { text.allMatches("barrier=[a-z_]+").sorted() }
        XCTAssertEqual(barriers(BarrierRules.groups.map(\.barriers).joined(separator: " ")), barriers(stock))
    }

    /// inc/name would label it by its ref or operator, and the block would draw it.
    func testTheNotesGoAheadOfTheNameRulesAndTheNamesAheadOfTheBlock() throws {
        let split = try run(BarrierSplitPass(), on: "include 'inc/name';\n" + stock, in: "points")
        let rules = try run(BarrierAccessPass(words: english), on: split, in: "points")
        let labels = rules.components(separatedBy: BarrierRules.note)[0]
        let parts = labels.components(separatedBy: "include 'inc/name'")
        for state in [
            "locked=yes", "locked!=yes & (foot=no | (foot!=* & access=no))",
            "locked!=yes & (foot=private | (foot!=* & access=private))"
        ] {
            XCTAssertTrue(parts[0].contains("barrier=gate & \(state) { name '${name} ("), state)
        }
        XCTAssertTrue(parts[0].contains(" | 'Gate ${ref} (locked)' | 'Gate (locked)' }"))
        XCTAssertTrue(parts[1].contains("barrier=gate { name '${name|def:Gate}' }"))
        XCTAssertFalse(labels.contains("[0x"))
        XCTAssertEqual(warnings, [])

        _ = try run(BarrierAccessPass(words: english), on: "a=b", in: "points")
        XCTAssertEqual(warnings.count, 2, "neither place")
    }
}

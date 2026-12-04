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

    /// Below it, the block would draw the barrier first.
    func testTheAccessLabelsGoAheadOfTheBlock() throws {
        let split = try run(BarrierSplitPass(), on: stock, in: "points")
        let rules = try run(BarrierAccessPass(words: english), on: split, in: "points")
        let labels = rules.components(separatedBy: BarrierRules.note)[0]
        for rule in [
            "barrier=gate & locked=yes { name '", "barrier=gate & locked!=yes & access=no { name '",
            "barrier=gate & locked!=yes & access!=no & foot=no { name '",
            "barrier=gate & locked!=yes & access=private & foot!=yes { name '", "barrier=gate { name '"
        ] { XCTAssertTrue(labels.contains(rule), rule) }
        XCTAssertFalse(labels.contains("[0x"))
        XCTAssertEqual(warnings, [])

        _ = try run(BarrierAccessPass(words: english), on: "a=b", in: "points")
        XCTAssertEqual(warnings.count, 1, "no block")
    }
}

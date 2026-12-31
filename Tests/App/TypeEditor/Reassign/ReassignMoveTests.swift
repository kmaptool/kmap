import XCTest

@testable import kmap

@MainActor
final class ReassignMoveTests: XCTestCase {
    func testAMoveToTheSameOrAWrongCodeIsRefused() async {
        let raw = "highway=path [0x16 resolution 22]"
        let rule = TypeRule(condition: "highway=path", tail: "resolution 22", raw: raw, line: 0)
        let move = ReassignMove(document: StyleDocument.load(RecipeFormFixture.plain), kind: .line, code: 0x16)
        let before = try? Data(contentsOf: RuleReassignments.file)
        XCTAssertEqual(move.make(rule, to: 0x16), t("that is the type it has already"))
        XCTAssertEqual(move.make(rule, to: 0x7ffffff), t("not a type this kind of element can take"))
        XCTAssertEqual(try? Data(contentsOf: RuleReassignments.file), before)
    }
}

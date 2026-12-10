import XCTest

@testable import kmap

final class SiblingSheetTests: DeriveTestCase {
    func testARuleOnAPaintedCodeTakesItsStrokes() throws {
        let trunk = try XCTUnwrap(rules.lines(for: "highway=trunk", kind: .line)?.first)
        let sheet = SiblingSheet(rules: rules, ladders: [key(trunk): [(0x10e0b, [18: 3])]])
            .lines(already: [])
        XCTAssertEqual(sheet.first, "@@ lines")
        XCTAssertEqual(sheet[1], "- " + trunk.text)
        XCTAssertEqual(sheet.last, "+ " + trunk.text)
        XCTAssertEqual(
            sheet.dropFirst(2).dropLast(),
            ["+ " + SheetRuleText.banded(trunk, to: 0x10e0b, resolutions: [18: 3])]
        )
    }

    func testNothingIsWrittenWhereTheRuleIsTakenOrPaintedAlready() throws {
        let trunk = try XCTUnwrap(rules.lines(for: "highway=trunk", kind: .line)?.first)
        let stroke: [SheetStroke] = [(0x10e0b, [18: 3])]
        XCTAssertEqual(SiblingSheet(rules: rules, ladders: [key(trunk): stroke]).lines(already: [trunk.text]), [])
        XCTAssertEqual(
            SiblingSheet(rules: rules, ladders: [key(trunk): stroke + [(0x02, [15: 3])]]).lines(already: []),
            [],
            "the rule's own code is in the ladder"
        )
        XCTAssertEqual(
            SiblingSheet(rules: rules, ladders: [key(trunk): [(0x06, [18: 3])]]).lines(already: []),
            [],
            "only routable strokes"
        )
    }

    func testARuleOverTwoLinesTakesNoStrokes() throws {
        let rail = try XCTUnwrap(rules.lines(for: "railway=rail", kind: .line)?.first)
        XCTAssertTrue(rail.isSplit)
        XCTAssertEqual(SiblingSheet(rules: rules, ladders: [key(rail): [(0x10e0b, [18: 3])]]).lines(already: []), [])
    }

    private func key(_ line: DefaultRuleLine) -> String { line.file + ":" + line.code }
}

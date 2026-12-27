import XCTest

@testable import kmap

final class SiblingSheetTests: DeriveTestCase {
    func testARuleOnAPaintedCodeTakesItsStrokes() throws {
        let trunk = try XCTUnwrap(rules.lines(for: "highway=trunk", kind: .line)?.first)
        let sheet = SiblingSheet(rules: rules, ladders: try ladders(trunk, [(0x10e0b, [18: 3])]))
            .lines(already: [])
        XCTAssertEqual(sheet.first, "@@ lines")
        XCTAssertEqual(sheet[1], "- " + trunk.text)
        XCTAssertEqual(sheet.last, "+ " + trunk.text)
        XCTAssertEqual(
            sheet.dropFirst(2).dropLast(),
            SheetRuleText.banded(trunk, to: 0x10e0b, resolutions: [18: 3]).map { "+ " + $0 }
        )
    }

    func testNothingIsWrittenWhereTheRuleIsTakenOrPaintedAlready() throws {
        let trunk = try XCTUnwrap(rules.lines(for: "highway=trunk", kind: .line)?.first)
        let stroke: [SheetStroke] = [(0x10e0b, [18: 3])]
        XCTAssertEqual(SiblingSheet(rules: rules, ladders: try ladders(trunk, stroke)).lines(already: [trunk.text]), [])
        XCTAssertEqual(
            SiblingSheet(rules: rules, ladders: try ladders(trunk, stroke + [(0x02, [15: 3])])).lines(already: []),
            [],
            "the rule's own code is in the ladder"
        )
        XCTAssertEqual(
            SiblingSheet(rules: rules, ladders: try ladders(trunk, [(0x06, [18: 3])])).lines(already: []),
            [],
            "only routable strokes"
        )
    }

    func testARoadThatIsLeftOutTakesNoStrokes() throws {
        let trunk = try XCTUnwrap(rules.lines(for: "highway=trunk", kind: .line)?.first)
        let sheet = SiblingSheet(
            rules: rules,
            ladders: try ladders(trunk, [(0x10e0b, [18: 3])]),
            undrawn: .of([.line: [try XCTUnwrap(trunk.number)]])
        )
        XCTAssertEqual(sheet.lines(already: []), [])
    }

    func testARuleOverTwoLinesTakesStrokesOverTwoLines() throws {
        let rail = try XCTUnwrap(rules.lines(for: "railway=rail", kind: .line)?.first)
        let second = try XCTUnwrap(rail.continuation)
        let sheet = SiblingSheet(rules: rules, ladders: try ladders(rail, [(0x10e0b, [18: 3])])).lines(already: [])
        XCTAssertEqual(sheet.prefix(4), ["@@ lines", "- " + rail.text, "- " + second, "+ " + rail.text])
        XCTAssertTrue(sheet[4].contains("[0x10e0b resolution 18-18 continue]"), sheet[4])
        XCTAssertEqual(sheet.suffix(2), ["+ " + rail.text, "+ " + second])
        XCTAssertEqual(sheet.count, 7)
    }

    private func ladders(_ line: DefaultRuleLine, _ strokes: [SheetStroke]) throws -> SheetLadders {
        var ladders = SheetLadders()
        ladders.note(line, on: try XCTUnwrap(line.number), strokes, weight: 9)
        return ladders
    }
}

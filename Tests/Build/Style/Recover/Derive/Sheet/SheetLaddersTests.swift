import XCTest

@testable import kmap

final class SheetLaddersTests: XCTestCase {
    private func line(_ text: String, file: String = "lines") throws -> DefaultRuleLine {
        try XCTUnwrap(DefaultRuleLine(file: file, text: text))
    }

    func testTheStrokesAreThoseOfTheRuleThatMostTellOf() throws {
        var ladders = SheetLadders()
        ladders.note(try line("a=b [0x01 resolution 20]"), on: 0x01, [(0x101, [20: 2])], weight: 2)
        ladders.note(try line("a=c [0x01 resolution 20]"), on: 0x01, [(0x102, [21: 5])], weight: 5)
        XCTAssertEqual(ladders.strokes(over: 0x01, in: "lines").map(\.type), [0x102])
        XCTAssertTrue(ladders.strokes(over: 0x01, in: "polygons").isEmpty)
        XCTAssertTrue(ladders.strokes(over: 0x02, in: "lines").isEmpty)
    }

    func testAStrokeThatAnotherWellSeenRuleIsWithoutIsOfItsObjects() throws {
        let enough = DeriveThresholds.fewestOutright
        for (weight, types) in [(enough, [0x101]), (enough - 1, [0x101, 0x102])] {
            var ladders = SheetLadders()
            ladders.note(
                try line("a=b [0x01 resolution 20]"),
                on: 0x01,
                [(0x101, [20: 2]), (0x102, [20: 2])],
                weight: 50
            )
            ladders.note(try line("a=c [0x01 resolution 20]"), on: 0x01, [(0x101, [20: 2])], weight: weight)
            XCTAssertEqual(ladders.strokes(over: 0x01, in: "lines").map(\.type), types)
        }
    }

    func testRulesThatGaveUpTheirNumberAreLeftOutWhereOnlyTheKeptAreAsked() throws {
        var ladders = SheetLadders()
        ladders.note(try line("a=b [0x07 resolution 20]"), on: 0x01, [(0x101, [20: 2])], weight: 9)
        XCTAssertEqual(ladders.strokes(over: 0x01, in: "lines").map(\.type), [0x101])
        XCTAssertTrue(ladders.strokes(over: 0x01, in: "lines", keptOnly: true).isEmpty)
    }
}

import XCTest

@testable import kmap

/// A footer too narrow for every hint keeps the last ones, saving and leaving, and marks the
/// omission.
@MainActor
final class HintFitTests: XCTestCase {
    func testTheLastHintsStayAndAnEllipsisMarksTheGap() async throws {
        let hints =
            (1...8).map { Hint(key: "k\($0)", label: "label \($0)") } + [
                Hint(key: "^S", label: "save"), Hint(key: "esc", label: "back")
            ]
        XCTAssertNil(HintFit.whole(hints, into: 60))
        let kept = HintFit.shortened(hints, into: 60)
        XCTAssertEqual(kept.suffix(2).map(\.key), ["^S", "esc"])
        XCTAssertTrue(kept.contains { $0.key.isEmpty && $0.label == "…" })
        XCTAssertEqual(kept.first?.key, "k1")
        XCTAssertEqual(HintFit.whole(hints, into: 500)?.count, hints.count)
    }

    /// Enter and Esc stay in any position of the list.
    func testEnterAndEscStayWhereverTheyStand() async throws {
        let hints =
            [Hint(key: Glyph.enter, label: "done"), Hint(key: "esc", label: "back")]
            + (1...8).map { Hint(key: "k\($0)", label: "label \($0)") }
        let kept = HintFit.shortened(hints, into: 60)
        XCTAssertEqual(kept.prefix(2).map(\.key), [Glyph.enter, "esc"])
        XCTAssertEqual(kept.suffix(2).map(\.key), ["k7", "k8"])
        XCTAssertTrue(kept.contains { $0.key.isEmpty && $0.label == "…" })
    }

    /// Where the last 2 do not fit beside Enter and Esc, those are dropped too.
    func testTheLastHintsWinWhenEnterAndEscLeaveNoRoom() async throws {
        let hints = [
            Hint(key: Glyph.enter, label: "done"), Hint(key: "esc", label: "back to the map's settings"),
            Hint(key: "↑↓", label: "scroll log"), Hint(key: "v", label: "detail")
        ]
        let kept = HintFit.shortened(hints, into: 40)
        XCTAssertEqual(kept.suffix(2).map(\.key), ["↑↓", "v"])
        XCTAssertFalse(kept.contains { $0.key == "esc" })
        XCTAssertTrue(kept.contains { $0.key.isEmpty && $0.label == "…" })
    }
}

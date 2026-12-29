import XCTest

@testable import kmap

/// The parts dropped from the header bar as its width shrinks.
final class WidgetsHeaderTests: XCTestCase {
    private let load = MachineLoad(
        cpu: 0.42,
        usedMemory: 25_769_803_776,
        totalMemory: 51_539_607_552
    )

    private func drawn(width: Int, title: String) -> String {
        let pieces = Widgets.headerRight(
            width: width,
            titleEnds: 9 + title.count,
            clock: "22:21:54",
            load: load
        )
        var row = Array(repeating: Character(" "), count: width)
        for piece in pieces {
            let start = piece.endsAt - piece.text.count
            for (i, c) in piece.text.enumerated() where start + i >= 0 && start + i < width {
                row[start + i] = c
            }
        }
        return String(row)
    }

    func testAWideBarCarriesEverything() {
        let row = drawn(width: 120, title: "Zoom plans")
        XCTAssertTrue(row.contains("22:21:54"))
        XCTAssertTrue(row.contains("24.0/48 GB"), row)
        XCTAssertTrue(row.contains("cpu 42%"), row)
        XCTAssertTrue(row.hasSuffix("22:21:54  "), "the clock ends two in from the edge")
    }

    func testANarrowBarKeepsOnlyTheClock() {
        let row = drawn(width: 34, title: "Zoom plans")
        XCTAssertTrue(row.contains("22:21:54"))
        XCTAssertFalse(row.contains("GB"), row)
        XCTAssertFalse(row.contains("cpu"), row)
    }

    /// The load numbers are dropped before the title is cut.
    func testALongTitleWins() {
        let short = drawn(width: 100, title: "Maps")
        let long = drawn(width: 100, title: String(repeating: "x", count: 60))
        XCTAssertTrue(short.contains("cpu 42%"))
        XCTAssertFalse(long.contains("cpu 42%"), long)
    }

    func testNoReadingMeansNoNumbers() {
        let pieces = Widgets.headerRight(
            width: 120,
            titleEnds: 20,
            clock: "22:21:54",
            load: MachineLoad(
                cpu: nil,
                usedMemory: 0,
                totalMemory: 0
            )
        )
        XCTAssertEqual(pieces.count, 1)
    }
}

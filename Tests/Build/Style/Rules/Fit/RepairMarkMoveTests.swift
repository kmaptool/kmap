import XCTest

@testable import kmap

final class RepairMarkMoveTests: RuleTestCase {
    private let link = "kmap:repair=* [0x0d road_class=0 road_speed=0 resolution 22]"

    private func moved(_ text: String, _ numbers: [Int: Int]) throws -> (text: String, count: Int) {
        try files.write(text, to: "lines")
        let count = try RepairMarkMove(moves: [.line: numbers]).apply(to: files)
        return (try read("lines"), count)
    }

    func testALinkMovesToANumberThatRoutes() throws {
        XCTAssertEqual(TypAugment.routableLines, 0x01...0x16)
        let (text, count) = try moved(link + "\na=b [0x0d]", [0x0d: 0x16])
        XCTAssertEqual(text, "kmap:repair=* [0x16 road_class=0 road_speed=0 resolution 22]\na=b [0x0d]")
        XCTAssertEqual(count, 1)
    }

    func testALinkWithNoSuchNumberIsDrawnOver() throws {
        XCTAssertEqual(
            try moved(link, [0x0d: 0x3f]).text,
            "kmap:repair=* [0x0d road_class=0 road_speed=0 resolution 22 continue]\nkmap:repair=* [0x3f resolution 22]"
        )
    }

    func testAMarkIsNotMovedOnFromItsNewNumber() throws {
        let marks = "kmap:repair=a [0x20 resolution 22]\nkmap:repair=b [0x21 resolution 22]"
        let (text, count) = try moved(marks, [0x20: 0x21, 0x21: 0x22])
        XCTAssertEqual(text, "kmap:repair=a [0x21 resolution 22]\nkmap:repair=b [0x22 resolution 22]")
        XCTAssertEqual(count, 2)
    }
}

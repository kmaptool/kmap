import XCTest

@testable import kmap

final class DrawOrderTableTests: XCTestCase {
    func testAnEntryIsReadHoweverItIsSpelt() throws {
        let table = TypSource.parse(
            """
            [_drawOrder]
            Type=0x04b,1
            type=32 , 2
            Type=0x10,3 ; an older kmap wrote its note here
            not an entry
            [end]
            """
        )
        // A missing entry would be added, not moved.
        for code in [0x4b, 0x32, 0x10] {
            let text = try DrawOrderEdit.setLevel(in: table, code: code, to: 5)
            XCTAssertEqual(text.components(separatedBy: "\n").filter { $0.hasSuffix(",5") }.count, 1)
            XCTAssertTrue(text.contains("not an entry"), "other lines are left as they are")
        }
    }

    func testTheLastEntryGoesWithItsNoteWhereTheTableEndsTheFile() {
        for repeated in 1...2 {
            let entry = ["; added by kmap", "Type=0x01,1"]
            var lines = ["[_drawOrder]", "Type=0x02,1"] + Array(repeating: entry, count: repeated).joined()
            DrawOrderTable.remove(1, from: &lines)
            XCTAssertEqual(lines, ["[_drawOrder]", "Type=0x02,1"])
        }
    }
}

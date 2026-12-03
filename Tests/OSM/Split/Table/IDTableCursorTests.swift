import XCTest

@testable import kmap

final class IDTableCursorTests: XCTestCase {
    func testACursorAnswersAsTheTableDoesInAnyOrder() {
        var random = SplitMix64(state: 5)
        let table = IDTable(expecting: 5000)
        var id: Int64 = 0
        for _ in 0..<5000 {
            id += Int64.random(in: 1...300, using: &random)
            table.append(id, UInt16(id % 100))
        }
        table.seal()
        let cursor = IDTableCursor(table)
        // Close steps, jumps ahead and steps back.
        var asked: Int64 = 0
        for _ in 0..<20_000 {
            asked += Int64.random(in: -200...500, using: &random)
            if asked > id { asked = 0 }
            XCTAssertEqual(cursor.value(for: asked), table.value(for: asked), "id \(asked)")
        }
    }
}

import XCTest

@testable import kmap

final class ExtraTilesTests: XCTestCase {
    func testACursorFindsEverySetInAnyOrder() {
        var random = SplitMix64(state: 3)
        var ids: [Int64] = [], id: Int64 = 0
        for _ in 0..<3000 {
            id += Int64.random(in: 1...90, using: &random)
            ids.append(id)
        }
        let extra = ExtraTiles(ids: ids, sets: ids.indices.map { Int32($0) })
        let places = Dictionary(uniqueKeysWithValues: ids.enumerated().map { ($1, $0) })
        var at = 0, asked: Int64 = 0
        for _ in 0..<20_000 {
            asked += Int64.random(in: -100...200, using: &random)
            if asked > id + 500 { asked = -5 }
            XCTAssertEqual(extra.set(of: asked, walking: &at), places[asked], "id \(asked)")
        }
    }

    func testAnEmptyTableHasNoSets() {
        var at = 0
        XCTAssertTrue(ExtraTiles().isEmpty)
        XCTAssertNil(ExtraTiles().set(of: 1, walking: &at))
    }
}

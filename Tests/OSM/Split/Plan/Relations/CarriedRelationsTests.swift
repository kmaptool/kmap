import XCTest

@testable import kmap

final class CarriedRelationsTests: XCTestCase {
    func testOnlySpreadOnesAreCarriedAndRingsAddToTheirTiles() {
        func record(_ type: String, _ tiles: Set<UInt16>) -> RelationRecord {
            var record = RelationRecord()
            record.take(type: type)
            record.directTiles = tiles
            return record
        }
        var carried = CarriedRelations(among: [
            1: record("multipolygon", [0, 2]), 2: record("restriction", [0, 1]), 3: record("multipolygon", [0]),
            4: record("route", [0, 1])
        ])
        XCTAssertEqual(Set(carried.ids), [1, 2])
        XCTAssertEqual(carried.filling, [1])
        carried.claim([[0, 1, 2]])
        XCTAssertEqual(carried.tiles, [1: [0, 1, 2], 2: [0, 1]])
    }
}

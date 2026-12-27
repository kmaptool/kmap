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

    func testTheyGoWhereTheirWaysCrossATile() {
        var street = RelationRecord(), other = RelationRecord()
        for (record, way) in [(0, Int64(10)), (1, 11)] {
            var made = RelationRecord()
            made.take(type: "street")
            made.memberWays = [way, 12]
            made.directTiles = [0, 2]
            if record == 0 { street = made } else { other = made }
        }
        let relations: [Int64: RelationRecord] = [1: street, 2: other]
        var carried = CarriedRelations(among: relations)
        carried.follow([10: [1], 13: [3]], of: relations)
        XCTAssertEqual(carried.tiles, [1: [0, 1, 2], 2: [0, 2]])
    }

    /// Its ring is not closed, and encloses nothing.
    func testARingKeepsTheTilesThatItsWaysCross() {
        var record = RelationRecord()
        record.take(type: "multipolygon")
        record.memberWays = [10]
        record.directTiles = [0, 2]
        var carried = CarriedRelations(among: [1: record])
        carried.follow([10: [1]], of: [1: record])
        carried.claim([[0, 2]])
        XCTAssertEqual(carried.tiles, [1: [0, 1, 2]])
    }
}

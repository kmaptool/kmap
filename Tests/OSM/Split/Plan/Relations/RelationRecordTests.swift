import XCTest

@testable import kmap

final class RelationRecordTests: XCTestCase {
    private func record(_ type: String) -> RelationRecord {
        var record = RelationRecord()
        record.take(type: type)
        return record
    }

    func testOnlyTheTypesMkgmapNeedsWholeCarryTheirMembers() {
        for type in ["multipolygon", "boundary"] {
            XCTAssertTrue(record(type).carriesMembers && record(type).fillsRings, type)
        }
        for type in ["restriction", "associatedStreet"] {
            XCTAssertTrue(record(type).carriesMembers && !record(type).fillsRings, type)
        }
        XCTAssertFalse(record("route").carriesMembers)
    }

    func testACarriedOneInSeveralTilesOrHoldingRelationsIsSpread() {
        var carried = record("restriction"), route = record("route")
        carried.directTiles = [1]
        XCTAssertFalse(carried.isSpread)
        carried.add(5, kind: .relation)
        XCTAssertTrue(carried.isSpread)
        route.directTiles = [1, 2]
        XCTAssertFalse(route.isSpread)
    }

    func testMembersAreKeptByKind() {
        var made = RelationRecord()
        made.add(1, kind: .node)
        made.add(2, kind: .way)
        made.add(3, kind: .relation)
        XCTAssertEqual([made.memberNodes, made.memberWays, made.memberRelations], [[1], [2], [3]])
    }
}

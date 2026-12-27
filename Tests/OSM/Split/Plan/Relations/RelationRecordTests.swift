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
        for type in ["restriction", "restriction:hgv", "associatedStreet", "street"] {
            XCTAssertTrue(record(type).carriesMembers && !record(type).fillsRings, type)
        }
        for type in ["route", "restrictions"] { XCTAssertFalse(record(type).carriesMembers, type) }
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

    func testACarriedOneIsSpreadUnlessItIsIn1TileOrOn1SideOfTheMap() {
        var sets = TileSets()
        let cut = sets.intern([1]), names = AreaNames()
        func isSpread(_ places: [WayPlace], node: UInt16? = 1, type: String = "multipolygon") -> Bool {
            var made = record(type)
            for place in places { made.take(way: place, named: sets) }
            if node != 1 { made.take(node: node, named: names) }
            return made.isSpread
        }
        XCTAssertFalse(isSpread([.tile(1), .tile(1)]))
        XCTAssertFalse(isSpread([.tile(1), .absent]))
        XCTAssertTrue(isSpread([.tile(1), .tile(2)]))
        XCTAssertTrue(isSpread([.tile(1), .beyond(.north)]))
        XCTAssertTrue(isSpread([.beyond(.north), .tile(1)]))
        XCTAssertTrue(isSpread([.tile(1), .set(cut)]), "a way that leaves the map")
        XCTAssertTrue(isSpread([.tile(1)], node: AreaNames.outside(on: .north)))
        XCTAssertFalse(isSpread([.tile(1)], node: nil))
        XCTAssertFalse(isSpread([.beyond(.north), .beyond([.north, .east])]))
        XCTAssertTrue(isSpread([.beyond(.north), .beyond(.east)]), "it may enclose the map")
        XCTAssertTrue(isSpread([.beyond(.north), .set(TileSets.empty)]))
        XCTAssertFalse(isSpread([.absent]))
        XCTAssertFalse(isSpread([.tile(1), .beyond(.north)], type: "route"))
    }

    /// A neighbour paints it, and may paint over it. Of a street a road may cross the neighbour.
    func testWhatIsNearAnotherTileIsCarried() {
        for (type, isCarried) in [("multipolygon", true), ("street", true), ("route", false)] {
            var near = record(type), inside = record(type)
            near.take(way: .tile(1), named: TileSets())
            near.take(way: .near(1), named: TileSets())
            inside.take(way: .tile(1), named: TileSets())
            XCTAssertEqual(near.isCarried, isCarried, type)
            XCTAssertFalse(near.isSpread || inside.isCarried, type)
        }
    }

    func testMembersAreKeptByKind() {
        var made = RelationRecord()
        made.add(1, kind: .node)
        made.add(2, kind: .way)
        made.add(3, kind: .relation)
        XCTAssertEqual([made.memberNodes, made.memberWays, made.memberRelations], [[1], [2], [3]])
    }
}

import XCTest

@testable import kmap

final class TileClaimsTests: XCTestCase {
    func testAWayInOneTileIsWrittenThereUnlessItLeavesTheMap() {
        var claims = TileClaims()
        XCTAssertNil(claims.onlyTile)
        XCTAssertEqual(claims.tiles, [])
        claims.claim(4)
        claims.claim(4)
        XCTAssertEqual(claims.onlyTile, 4)
        XCTAssertFalse(claims.leavesTheMap)
        claims.leave(on: .north)
        XCTAssertTrue(claims.leavesTheMap)
        XCTAssertEqual(claims.sides, [], "a tile has some of it")
        XCTAssertNil(claims.onlyTile)
        XCTAssertEqual(claims.tiles, [4])
    }

    func testAWayBeyondTheMapIsOnTheSidesOfAllItsNodes() {
        var claims = TileClaims()
        claims.leave(on: [.north, .east])
        XCTAssertEqual(claims.sides, [.north, .east])
        claims.leave(on: .north)
        XCTAssertEqual(claims.sides, .north)
        claims.leave(on: .west)
        XCTAssertEqual(claims.sides, [])
    }

    func testMoreTilesThanTheListHoldsAreAllKept() {
        var claims = TileClaims()
        for tile in UInt16(0)..<30 { claims.claim(tile % 20) }
        XCTAssertEqual(claims.tiles, Set(0..<20))
        XCTAssertNil(claims.onlyTile)
    }
}

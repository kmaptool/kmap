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
        claims.leavesTheMap = true
        XCTAssertNil(claims.onlyTile)
        XCTAssertEqual(claims.tiles, [4])
    }

    func testMoreTilesThanTheListHoldsAreAllKept() {
        var claims = TileClaims()
        for tile in UInt16(0)..<30 { claims.claim(tile % 20) }
        XCTAssertEqual(claims.tiles, Set(0..<20))
        XCTAssertNil(claims.onlyTile)
    }
}

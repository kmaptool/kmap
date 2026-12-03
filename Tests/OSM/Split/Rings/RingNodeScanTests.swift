import XCTest

@testable import kmap

final class RingNodeScanTests: XCTestCase {
    func testOnlyTheWantedNodesGoIntoTheTable() {
        let coords = RingCoords(ids: [2, 5])
        var scan = RingNodeScan(wanted: WantedIDs(sorted: [2, 5]), coords: coords, file: 0)
        for id in Int64(1)...4 { scan.node(id: id, lat: 90, lon: -180, tags: [], block: OSMBlock()) }
        XCTAssertEqual(coords[2], MapPoint(lat: MapUnits.of(90), lon: -MapUnits.halfCircle))
        XCTAssertNil(coords[5])
    }
}

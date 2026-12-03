import XCTest

@testable import kmap

final class OrderedRingNodeScanTests: XCTestCase {
    func testEveryCopyOfAWantedNodeIsGatheredInOrder() {
        var scan = OrderedRingNodeScan(wanted: WantedIDs(sorted: [2, 5]))
        for (id, lat) in [(5, 90), (3, 0), (5, -90), (2, 0)] as [(Int64, Double)] {
            scan.node(id: id, lat: lat, lon: 0, tags: [], block: OSMBlock())
        }
        XCTAssertEqual(scan.found.map(\.rank), [1, 1, 0])
        XCTAssertEqual(scan.found.map(\.point.lat), [MapUnits.of(90), MapUnits.of(-90), 0])
        scan.clear()
        XCTAssertTrue(scan.found.isEmpty)
    }
}

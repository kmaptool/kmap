import XCTest

@testable import kmap

final class WayRefsScanTests: XCTestCase {
    func testOnlyTheWantedWaysAreKept() {
        var scan = WayRefsScan(wanted: WantedIDs([2, 5]))
        for id in Int64(1)...5 { scan.way(id: id, refs: [id, id + 1], keys: [], values: [], block: OSMBlock()) }
        XCTAssertEqual(scan.refs, [2: [2, 3], 5: [5, 6]])
        scan.way(id: 2, refs: [9], keys: [], values: [], block: OSMBlock())
        XCTAssertEqual(scan.refs[2], [2, 3], "the first copy stands")
        scan.clear()
        XCTAssertTrue(scan.refs.isEmpty)
    }
}

import XCTest

@testable import kmap

final class WayRefsScanTests: XCTestCase {
    func testOnlyTheWantedWaysAreKept() {
        var scan = WayRefsScan(wanted: WantedIDs([2, 5]), lastStands: true)
        for id in Int64(1)...5 { scan.way(id: id, refs: [id, id + 1], keys: [], values: [], block: OSMBlock()) }
        XCTAssertEqual(scan.refs, [2: [2, 3], 5: [5, 6]])
        scan.way(id: 2, refs: [9], keys: [], values: [], block: OSMBlock())
        XCTAssertEqual(scan.refs[2], [9])
        scan.clear()
        XCTAssertTrue(scan.refs.isEmpty)
        scan = WayRefsScan(wanted: WantedIDs([2]), lastStands: false)
        for node in Int64(1)...2 { scan.way(id: 2, refs: [node], keys: [], values: [], block: OSMBlock()) }
        XCTAssertEqual(scan.refs[2], [1])
    }
}

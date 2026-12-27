import XCTest

@testable import kmap

final class WayBlocksTests: XCTestCase {
    /// The way is in 2 blobs, as in a file joined from 2 extracts.
    func testTheLastCopyOfAWayIsTaken() throws {
        let url = try scratchFolder().appendingPathComponent("x.osm.pbf"), writer = try PBFWriter(to: url)
        writer.header(bbox: nil)
        writer.ways([PBFWay(id: 7, refs: [1, 2], tags: []), PBFWay(id: 8, refs: [5, 6], tags: [])])
        writer.ways([PBFWay(id: 7, refs: [3, 4], tags: [])])
        writer.ways([PBFWay(id: 20, refs: [9, 9], tags: [])])
        try writer.finish()
        let reader = PBFReader(url: url)
        var blocks = WayBlocks(), blob = 0
        for ids: ClosedRange<Int64>? in [7...8, 7...7, 20...20, nil] {
            blocks.add(ids, of: blob)
            blob += 1
        }
        XCTAssertEqual(try blocks.refs(of: [7], by: reader), [7: [3, 4]])
        XCTAssertEqual(try blocks.refs(of: [8, 20], by: reader), [8: [5, 6], 20: [9, 9]])
        XCTAssertEqual(try blocks.refs(of: [9], by: reader), [:])
    }
}

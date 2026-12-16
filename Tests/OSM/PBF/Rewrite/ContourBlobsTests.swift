import XCTest

@testable import kmap

final class ContourBlobsTests: PBFTestCase {
    /// 3 blobs of nodes, then 2 of ways.
    private func contours(_ name: String, from first: Int64) throws -> URL {
        let writer = try PBFWriter(to: path(name))
        writer.header()
        for at in Int64(0)..<3 { writer.nodes([PBFNode(id: first + at, lat: 1, lon: 1, tags: [])]) }
        for at in Int64(0)..<2 { writer.ways([PBFWay(id: first + 10 + at, refs: [first], tags: [])]) }
        try writer.finish()
        return path(name)
    }

    func testTheNodesOfEveryFileAreCopiedAndThenTheWays() throws {
        var blobs = ContourBlobs(files: [try contours("a.pbf", from: 100), try contours("b.pbf", from: 200)])
        let writer = try PBFWriter(to: path("out.pbf"))
        writer.header()
        XCTAssertEqual(try blobs.copy(.nodes, into: writer), 6)
        XCTAssertEqual(try blobs.copy(.ways, into: writer), 4)
        try writer.finish()
        var order = ElementSequence()
        try PBFReader(url: path("out.pbf")).read(into: &order)
        XCTAssertEqual(order.seen.map(\.id), [100, 101, 102, 200, 201, 202, 110, 111, 210, 211])
        XCTAssertEqual(try blobKinds(of: path("out.pbf")).filter { $0 == PBFSchema.headerBlob }.count, 1)
    }

    func testTheWaysCanBeFirst() throws {
        var blobs = ContourBlobs(files: [try contours("a.pbf", from: 100)])
        let writer = try PBFWriter(to: path("out.pbf"))
        XCTAssertEqual(try blobs.copy(.ways, into: writer), 2)
        XCTAssertEqual(try blobs.copy(.nodes, into: writer), 3)
    }
}

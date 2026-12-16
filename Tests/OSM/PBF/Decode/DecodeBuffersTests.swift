import XCTest

@testable import kmap

/// A slice for the sink points into the buffer, so a reused buffer keeps its address. The addresses
/// are counted, as the buffer moves when it grows.
final class DecodeBuffersTests: PBFTestCase {
    private func fileWithManyWays(_ count: Int) throws -> URL {
        let url = folder.appendingPathComponent("ways.osm.pbf")
        let writer = try PBFWriter(to: url)
        writer.header()
        var batch: [PBFWay] = []
        for id in 1...count {
            batch.append(
                PBFWay(
                    id: Int64(id),
                    refs: (0..<8).map { Int64(id * 10 + $0) },
                    tags: [("highway", "path"), ("name", "way \(id)")]
                )
            )
        }
        writer.ways(batch)
        try writer.finish()
        return url
    }

    /// Scattered addresses only: an allocator may return the same one for a new buffer of the same
    /// size.
    func testAWayDoesNotGetAFreshBufferEveryTime() throws {
        let url = try fileWithManyWays(2000)
        var seen = AddressSink()
        try PBFReader(url: url).read(into: &seen)

        XCTAssertEqual(seen.ways, 2000)
        // Thousands with a new array for each way.
        XCTAssertLessThan(
            seen.wayRefs.count,
            8,
            "way refs are landing in \(seen.wayRefs.count) different buffers"
        )
        XCTAssertLessThan(
            seen.wayKeys.count,
            8,
            "way keys are landing in \(seen.wayKeys.count) different buffers"
        )
    }

    /// The tags of all the nodes are slices of 1 buffer, 1 entry apart for the 0 between them.
    func testDenseNodesShareOneBufferToo() throws {
        let url = folder.appendingPathComponent("nodes.osm.pbf")
        let writer = try PBFWriter(to: url)
        writer.header()
        writer.nodes(
            (1...4000).map {
                PBFNode(
                    id: Int64($0),
                    lat: 44 + Double($0) / 100_000,
                    lon: 33 + Double($0) / 100_000,
                    tags: [("place", "hamlet")]
                )
            }
        )
        try writer.finish()

        var seen = AddressSink()
        try PBFReader(url: url).read(into: &seen)
        XCTAssertEqual(seen.nodes, 4000)
        XCTAssertEqual(seen.nodeTags.count, 4000, "every node here carries a tag")

        var consecutive = 0
        for (previous, next) in zip(seen.nodeTags, seen.nodeTags.dropFirst()) {
            let expected = previous.at + UInt((previous.count + 1) * MemoryLayout<Int32>.stride)
            if next.at == expected { consecutive += 1 }
        }
        // Not all: the buffer starts anew with a block.
        XCTAssertGreaterThan(
            consecutive,
            seen.nodeTags.count - 10,
            "dense tags are not running end to end through one buffer"
        )
    }

    /// `Array(slice)` of a whole buffer shares it. The refs here are 1 byte each, as many as the
    /// buffer has room for.
    func testCopiesKeptByASinkDoNotTakeTheBuffer() throws {
        let url = path("short-refs.osm.pbf")
        try written(to: url) { writer in
            writer.ways((1...2000).map { PBFWay(id: $0, refs: Array(1...10), tags: [("highway", "path")]) })
        }
        var sharing = CopyingSink(exact: false)
        try PBFReader(url: url).read(into: &sharing)
        var copying = CopyingSink(exact: true)
        try PBFReader(url: url).read(into: &copying)
        XCTAssertLessThan(
            sharing.addresses.count,
            8,
            "Array(refs) took the buffer away: \(sharing.addresses.count) addresses"
        )
        XCTAssertLessThan(
            copying.addresses.count,
            8,
            "exactly took the buffer away: \(copying.addresses.count) addresses"
        )
        XCTAssertEqual(copying.kept.map(\.count), sharing.kept.map(\.count))
    }
}

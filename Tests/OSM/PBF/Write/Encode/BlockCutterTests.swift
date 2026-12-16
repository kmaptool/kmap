import XCTest

@testable import kmap

final class BlockCutterTests: PBFTestCase {
    private func lengths(_ write: (PBFWriter) -> Void) throws -> [Int] {
        _ = try bytes("cut.pbf", write)
        var counts: [Int] = []
        try PBFReader(url: path("cut.pbf"))
            .readInOrder(make: { ElementSequence() }) { block in
                counts.append(block.seen.count)
                block.seen = []
            }
        return counts
    }

    func testABlockHas16000ElementsAtMost() throws {
        let cut = [16_000, 16_000, 8_000]
        let ids = Int64(1)...40_000
        XCTAssertEqual(try lengths { $0.nodes(ids.map { PBFNode(id: $0, lat: 1, lon: 1, tags: []) }) }, cut)
        XCTAssertEqual(try lengths { $0.ways(ids.map { PBFWay(id: $0, refs: [1], tags: []) }) }, cut)
        XCTAssertEqual(try lengths { $0.relations(ids.map { PBFRelation(id: $0, members: [], tags: []) }) }, cut)
    }

    func testTheStringsCountForTheSizeOfABlock() throws {
        func tags(_ id: Int64) -> [(String, String)] { [("name", "\(id) " + String(repeating: "x", count: 2000))] }
        let ids = Int64(1)...12_000
        XCTAssertEqual(try lengths { $0.ways(ids.map { PBFWay(id: $0, refs: [1], tags: tags($0)) }) }.count, 2)
        XCTAssertEqual(
            try lengths { $0.relations(ids.map { PBFRelation(id: $0, members: [], tags: tags($0)) }) }.count,
            2
        )
    }

    func testASliceOfOneElementIsWritten() throws {
        let run = NodeRun((Int64(1)...3).map { PBFNode(id: $0, lat: 1, lon: 1, tags: []) })
        _ = try bytes("a.pbf") { $0.nodes(runs: [(run, 0..<1), (run, 1..<3)]) }
        XCTAssertEqual(try read(path("a.pbf")).nodes.map(\.id), [1, 2, 3])
    }
}

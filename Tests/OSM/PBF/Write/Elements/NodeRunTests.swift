import XCTest

@testable import kmap

final class NodeRunTests: NodeRunTestCase {
    func testNodesComeOutInIDOrderHoweverTheyWentIn() throws {
        let out = try roundTrip { writer in
            writer.nodes([
                PBFNode(id: 900, lat: 1, lon: 1, tags: []),
                PBFNode(id: 3, lat: 2, lon: 2, tags: []),
                PBFNode(id: 47, lat: 3, lon: 3, tags: [])
            ])
        }
        XCTAssertEqual(out.nodes.map(\.id), [3, 47, 900])
        XCTAssertEqual(out.nodes[0].lat, 2, accuracy: 1e-7)
        XCTAssertEqual(out.nodes[2].lat, 1, accuracy: 1e-7)
    }

    func testNodeRunsOutOfOrderAreSortedAsTheNodesWouldBe() throws {
        let nodes = sampleNodes(0..<300)
        let late = run(of: Array(nodes[150...])), early = run(of: Array(nodes[..<150]))
        XCTAssertEqual(
            try bytes("a.pbf") { $0.nodes(runs: [(late, 0..<150), (early, 0..<150)]) },
            try bytes("b.pbf") { $0.nodes(Array(nodes[150...]) + Array(nodes[..<150])) }
        )
        // The same id twice does not ascend either.
        let twice = run(of: [nodes[5], nodes[5]])
        XCTAssertEqual(
            try bytes("c.pbf") { $0.nodes(runs: [(twice, 0..<2)]) },
            try bytes("d.pbf") { $0.nodes([nodes[5], nodes[5]]) }
        )
    }
}

import XCTest

@testable import kmap

final class WayScanTests: SplitTestCase {
    /// Nodes 1 and 2 in tile 0, 3 and 4 in tile 1 with 4 in the band of tile 0, 5 beyond the map.
    private func scanned(_ ways: [PBFWriter.Way], _ relations: [PBFWriter.Relation] = []) throws -> WayScan {
        let band = 2048 + TileOverlap.shape / Self.fixtureScale / 2
        let nodes = try placed(
            [extract("n.osm.pbf", nodes: [(1, 100), (2, 200), (3, 4000), (4, band), (5, 9000)])],
            in: sideBySide
        )
        let url = path("ways-\(UUID().uuidString).osm.pbf")
        let writer = try PBFWriter(to: url)
        writer.header()
        if !ways.isEmpty { writer.ways(ways) }
        if !relations.isEmpty { writer.relations(relations) }
        try writer.finish()
        var scan = WayScan(nodes: nodes)
        try PBFReader(url: url).read(into: &scan)
        return scan
    }

    private func tiles(_ scan: WayScan) -> [Int64: Set<UInt16>] {
        Dictionary(
            uniqueKeysWithValues: scan.ways.map { way in
                switch way.target {
                case .one(let tile): (way.id, [tile])
                case .span(let span): (way.id, scan.spans[Int(span)])
                }
            }
        )
    }

    func testAWayTouchesTheTilesOfItsNodes() throws {
        let scan = try scanned([
            .init(id: 10, refs: [1, 2], tags: []), .init(id: 11, refs: [2, 3], tags: []),
            .init(id: 12, refs: [9], tags: [])
        ])
        XCTAssertEqual(tiles(scan), [10: [0], 11: [0, 1], 12: []], "a way with no node held is nowhere")
        XCTAssertEqual(scan.ways.first?.target, .one(0))
    }

    func testOnlyWhatIsDrawnAndNotRoutedReachesTheBand() throws {
        let scan = try scanned([
            .init(id: 10, refs: [3, 4], tags: [("highway", "track")]), .init(id: 11, refs: [3, 4, 3, 3], tags: []),
            .init(id: 12, refs: [3, 4], tags: [("contour", "elevation")]),
            .init(id: 13, refs: [3, 4], tags: [("contour", "other")])
        ])
        XCTAssertEqual(tiles(scan), [10: [1], 11: [0, 1], 12: [0, 1], 13: [1]])
    }

    func testAWayLeavingTheMapIsWrittenWhole() throws {
        XCTAssertEqual(try scanned([.init(id: 10, refs: [1, 5], tags: [])]).ways.first?.target, .span(0))
    }

    func testARelationKnowsTheTilesOfItsNodesAndWhatItMisses() throws {
        func relation(_ id: Int64, nodes: [Int64]) -> PBFWriter.Relation {
            let members = nodes.map { PBFWriter.Relation.Member(kind: 0, ref: $0, role: "") }
            return .init(id: id, members: members + [.init(kind: 1, ref: 77, role: "")], tags: [("type", "boundary")])
        }
        let relations = try scanned([], [relation(20, nodes: [1, 3]), relation(21, nodes: [1, 9])]).relations
        XCTAssertEqual(relations.map(\.record.directTiles), [[0, 1], [0]])
        XCTAssertEqual(relations.map(\.record.hasMissingMember), [false, true])
        XCTAssertEqual(relations.map(\.record.memberWays), [[77], [77]])
        XCTAssertTrue(relations.allSatisfy(\.record.fillsRings))
    }
}

import XCTest

@testable import kmap

final class WayScanTests: SplitTestCase {
    /// Nodes 1 and 2 in tile 0, 3 and 4 in tile 1 with 4 in the band of tile 0, 5 beyond the map.
    private func scanned(_ ways: [PBFWay], _ relations: [PBFRelation] = []) throws -> WayScan {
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
                switch way.extent {
                case .one(let tile), .near(let tile): (way.id, [tile])
                case .span(let span): (way.id, scan.spans[Int(span)].tiles)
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
        XCTAssertEqual(scan.ways.first?.extent, .one(0))
    }

    func testOnlyWhatIsDrawnAndNotRoutedReachesTheBand() throws {
        let scan = try scanned([
            .init(id: 10, refs: [3, 4], tags: [("highway", "track")]), .init(id: 11, refs: [3, 4, 3, 3], tags: []),
            .init(id: 12, refs: [3, 4], tags: [("contour", "elevation")]),
            .init(id: 13, refs: [3, 4], tags: [("contour", "other")])
        ])
        XCTAssertEqual(tiles(scan), [10: [1], 11: [0, 1], 12: [0, 1], 13: [1]])
        XCTAssertEqual(scan.ways.first?.extent, .near(1))
    }

    func testAWayLeavingTheMapIsWrittenWhole() throws {
        XCTAssertEqual(try scanned([.init(id: 10, refs: [1, 5], tags: [])]).ways.first?.extent, .span(0))
    }

    func testASegmentInNo1TileIsAJump() throws {
        let scan = try scanned([
            .init(id: 10, refs: [1, 2, 3, 4], tags: []), .init(id: 11, refs: [1, 9, 3], tags: []),
            .init(id: 12, refs: [5, 5], tags: [])
        ])
        XCTAssertEqual(scan.spans.map { $0.jumps.map { [$0.from, $0.to] } }, [[[2, 3]], [[1, 3]], []])
        XCTAssertEqual(scan.spans.map(\.leavesTheMap), [false, false, true])
    }

    func testAWayBeyondTheMapIsNowhereUnlessItMayCrossIt() throws {
        let nodes = NodeAreas(expecting: 8)
        let sides: [MapSides] = [[.north, .west], .north, [.north, .east], .east, [.south, .east], [.south, .west]]
        nodes.table.append(ids: Array(1...6), values: sides.map(AreaNames.outside))
        nodes.table.seal()
        let url = path("beyond.osm.pbf"), writer = try PBFWriter(to: url)
        writer.header()
        writer.ways([
            .init(id: 10, refs: [1, 2, 3, 1], tags: []), .init(id: 11, refs: [1, 2, 3, 4, 5, 6, 1], tags: []),
            .init(id: 12, refs: [1, 2, 3, 4], tags: []), .init(id: 13, refs: [2, 4], tags: []),
            .init(id: 14, refs: [9], tags: [])
        ])
        try writer.finish()
        var scan = WayScan(nodes: nodes)
        try PBFReader(url: url).read(into: &scan)
        XCTAssertEqual(scan.spans.map(\.sides), [.north, [], [], [], .all])
        XCTAssertEqual(scan.spans.map(\.isNowhere), [true, false, true, false, true])
        XCTAssertEqual(scan.spans.map(\.isWideRing), [false, true, false, false, false])
        XCTAssertEqual(scan.spans.map(\.jumps.count), [0, 0, 0, 1, 0], "round a corner of the map")
    }

    func testARingIsWideUnless1BandHoldsIt() throws {
        let scan = try scanned([
            .init(id: 10, refs: [3, 4, 3, 3], tags: []), .init(id: 11, refs: [1, 3, 4, 1], tags: []),
            .init(id: 12, refs: [1, 4, 2, 1], tags: []),
            .init(id: 13, refs: [1, 3, 4, 1], tags: [("contour", "elevation")])
        ])
        XCTAssertEqual(scan.spans.map(\.isWideRing), [false, true, false, false])
        XCTAssertEqual(scan.spans.map(\.isShape), [true, true, true, true])
    }

    func testARelationKnowsTheTilesOfItsNodesAndWhatItMisses() throws {
        func relation(_ id: Int64, nodes: [Int64]) -> PBFRelation {
            let members = nodes.map { PBFMember(kind: 0, ref: $0, role: "") }
            return .init(id: id, members: members + [.init(kind: 1, ref: 77, role: "")], tags: [("type", "boundary")])
        }
        let relations = try scanned([], [relation(20, nodes: [1, 3]), relation(21, nodes: [1, 9])]).relations
        XCTAssertEqual(relations.map(\.record.directTiles), [[0, 1], [0]])
        XCTAssertEqual(relations.map(\.record.hasMissingMember), [false, true])
        XCTAssertEqual(relations.map(\.record.memberWays), [[77], [77]])
        XCTAssertTrue(relations.allSatisfy(\.record.fillsRings))
    }
}

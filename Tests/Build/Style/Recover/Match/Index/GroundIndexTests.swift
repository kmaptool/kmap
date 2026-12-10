import XCTest

@testable import kmap

final class GroundIndexTests: MatchTestCase {
    private let frame = BBox(minLon: 34, minLat: 44, maxLon: 35, maxLat: 45)

    func testTheTaggedObjectsInTheFrameAreIndexed() throws {
        XCTAssertEqual(try GroundIndex(extract: extract(), frame: frame).nodes.map(\.id), [1])
    }

    func testAFrameAcross180KeepsBothItsSides() throws {
        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("ground-\(UUID().uuidString.prefix(6))")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appendingPathComponent("seam.osm.pbf")
        let writer = try PBFWriter(to: url)
        writer.header()
        writer.nodes([
            PBFWriter.Node(id: 1, lat: -17, lon: 179, tags: [("place", "village")]),
            PBFWriter.Node(id: 2, lat: -17, lon: -179, tags: [("place", "village")]),
            PBFWriter.Node(id: 3, lat: -17, lon: -170, tags: [("place", "village")])
        ])
        try writer.finish()
        let seam = BBox(minLon: 177, minLat: -20, maxLon: 182, maxLat: -15)
        XCTAssertEqual(try GroundIndex(extract: url, frame: seam).nodes.map(\.id).sorted(), [1, 2])
    }

    func testARaisedStopEndsTheReading() throws {
        let url = try extract()
        let stop = StopFlag()
        stop.raise()
        XCTAssertThrowsError(try GroundIndex(extract: url, frame: frame, stop: stop)) {
            XCTAssertTrue($0 is CancellationError, "\($0)")
        }
    }

    func testABorderSharedByTwoDistrictsIsIndexed() throws {
        let west = PBFWriter.Relation(
            id: 100,
            members: [.init(kind: 1, ref: 10, role: "outer")],
            tags: [("type", "boundary"), ("boundary", "administrative"), ("admin_level", "6")]
        )
        let east = PBFWriter.Relation(
            id: 101,
            members: [.init(kind: 1, ref: 10, role: "outer")],
            tags: [("type", "boundary"), ("boundary", "administrative"), ("admin_level", "4")]
        )
        let index = try ground(
            nodes: Array(1...6),
            ways: [(10, Array(1...6), [])],
            relations: [west, east]
        )
        XCTAssertEqual(named(Array(1...6), in: index), 10)
        XCTAssertEqual(index.ways.first?.tags["admin_level"], "4", "the wider boundary")
    }

    func testAWaySharedByAWoodAndABorderIsNobodys() throws {
        let wood = PBFWriter.Relation(
            id: 100,
            members: [.init(kind: 1, ref: 10, role: "outer")],
            tags: [("type", "multipolygon"), ("landuse", "forest")]
        )
        let border = PBFWriter.Relation(
            id: 101,
            members: [.init(kind: 1, ref: 10, role: "outer")],
            tags: [("type", "boundary"), ("boundary", "administrative")]
        )
        let index = try ground(
            nodes: Array(1...6),
            ways: [(10, Array(1...6), [])],
            relations: [wood, border]
        )
        XCTAssertTrue(index.ways.isEmpty)
    }

    func testNodesOutOfOrderAreStillFound() throws {
        let index = try ground(nodes: [3, 2, 1], ways: [(10, [1, 2, 3], [("highway", "path")])])
        XCTAssertEqual(named([1, 2, 3], in: index), 10)
    }

    private func extract() throws -> URL {
        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("ground-\(UUID().uuidString.prefix(6))")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appendingPathComponent("places.osm.pbf")
        let writer = try PBFWriter(to: url)
        writer.header()
        writer.nodes([PBFWriter.Node(id: 1, lat: 44.5, lon: 34.5, tags: [("place", "village")])])
        try writer.finish()
        return url
    }
}

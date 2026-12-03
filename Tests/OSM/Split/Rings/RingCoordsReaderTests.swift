import XCTest

@testable import kmap

final class RingCoordsReaderTests: SplitTestCase {
    func testANodeTwiceInOneFileTakesItsLastPlaceEveryTime() throws {
        // In 2 blocks, read in either order.
        let url = path("twice.osm.pbf")
        let writer = try PBFWriter(to: url)
        writer.header()
        writer.nodes([PBFWriter.Node(id: 7, lat: 1, lon: 1, tags: []), PBFWriter.Node(id: 8, lat: 1, lon: 1, tags: [])])
        writer.nodes([PBFWriter.Node(id: 7, lat: 2, lon: 2, tags: [])])
        try writer.finish()
        for _ in 0..<20 {
            let coords = try reader([url]).read([7, 8])
            XCTAssertEqual(coords[7]?.lat, MapUnits.of(2))
            XCTAssertEqual(coords[7]?.lon, MapUnits.of(2))
            XCTAssertEqual(coords[8]?.lat, MapUnits.of(1))
        }
    }

    func testOverlappingFilesKeepTheEarlierFilesPlace() throws {
        func file(_ name: String, _ blocks: [[(Int64, Double)]]) throws -> URL {
            let url = path(name)
            let writer = try PBFWriter(to: url)
            writer.header()
            for block in blocks {
                writer.nodes(block.map { PBFWriter.Node(id: $0.0, lat: $0.1, lon: $0.1, tags: []) })
            }
            try writer.finish()
            return url
        }
        let first = try file("first.osm.pbf", [[(7, 1)]])
        let second = try file("second.osm.pbf", [[(7, 3), (9, 3)], [(7, 4), (9, 5)]])
        let coords = try reader([first, second]).read([7, 9])
        XCTAssertEqual(coords[7]?.lat, MapUnits.of(1))
        XCTAssertEqual(coords[9]?.lat, MapUnits.of(3))
    }

    func testNothingWantedReadsNothing() throws {
        let coords = try reader([path("absent.osm.pbf")]).read([])
        XCTAssertNil(coords[1])
    }

    func testANodeInNoFileHasNoPlace() throws {
        let url = try nodeFile("one.osm.pbf", [[(7, 1, 1)]])
        let coords = try reader([url]).read([7, 8])
        XCTAssertNotNil(coords[7])
        XCTAssertNil(coords[8])
    }

    private func reader(_ inputs: [URL]) -> RingCoordsReader {
        RingCoordsReader(inputs: SplitInputs(inputs), log: { _ in })
    }
}

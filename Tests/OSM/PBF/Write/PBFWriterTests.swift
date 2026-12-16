import XCTest

@testable import kmap

final class PBFWriterTests: PBFTestCase {
    /// It may be the user's backup.
    func testWritingOverAFileKeepsAnOldBesideIt() throws {
        let out = folder.appendingPathComponent("out.osm.pbf")
        let backup = folder.appendingPathComponent("out.osm.pbf.old")
        try Data("earlier".utf8).write(to: out)
        try Data("backup".utf8).write(to: backup)
        let writer = try PBFWriter(to: out)
        writer.nodes([PBFNode(id: 1, lat: 1, lon: 1, tags: [])])
        try writer.finish()
        XCTAssertEqual(try Data(contentsOf: backup), Data("backup".utf8))
        XCTAssertEqual(
            Set(try FileManager.default.contentsOfDirectory(atPath: folder.path)),
            ["out.osm.pbf", "out.osm.pbf.old"]
        )
    }

    func testWritingOverALongerFileLeavesNoneOfIt() throws {
        let folder = path("over")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appendingPathComponent("out.osm.pbf")
        try roundTrip(
            { writer in
                writer.nodes((1...5000).map { PBFNode(id: Int64($0), lat: 1, lon: 1, tags: []) })
            },
            file: url
        )
        let out = try roundTrip(
            { writer in
                writer.nodes([PBFNode(id: 9, lat: 0, lon: 0, tags: [])])
            },
            file: url
        )
        XCTAssertEqual(out.nodes.map(\.id), [9])
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: folder.path), ["out.osm.pbf"])
    }

    func testAWriterStoppedMidwayLeavesTheEarlierFileAndNothingElse() throws {
        let folder = path("stopped")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appendingPathComponent("out.osm.pbf")
        try roundTrip({ writer in writer.nodes([PBFNode(id: 1, lat: 1, lon: 1, tags: [])]) }, file: url)
        let earlier = try Data(contentsOf: url)

        do {
            let writer = try PBFWriter(to: url)
            writer.header()
            writer.nodes((1...5000).map { PBFNode(id: Int64($0), lat: 2, lon: 2, tags: []) })
        }

        XCTAssertEqual(try Data(contentsOf: url), earlier)
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: folder.path), ["out.osm.pbf"])
    }

    func testAnEmptyBatchWritesNothingAtAll() throws {
        let out = try roundTrip { writer in
            writer.nodes([])
            writer.ways([])
            writer.relations([])
        }
        XCTAssertTrue(out.nodes.isEmpty)
        XCTAssertTrue(out.ways.isEmpty)
        XCTAssertTrue(out.relations.isEmpty)
    }

    func testFinishCanBeCalledTwiceWithoutHarm() throws {
        let url = path("twice.osm.pbf")
        let writer = try PBFWriter(to: url)
        writer.header()
        writer.nodes([PBFNode(id: 1, lat: 0, lon: 0, tags: [])])
        try writer.finish()
        let size = try FileManager.default.attributesOfItem(atPath: url.path)[.size] as? Int
        try writer.finish()
        let after = try FileManager.default.attributesOfItem(atPath: url.path)[.size] as? Int
        XCTAssertEqual(size, after)
    }

    func testAFileLargerThanTheFlushThresholdIsWrittenWhole() throws {
        let url = path("streamed.osm.pbf")
        let out = try roundTrip(
            { writer in
                for batch in 0..<12 {
                    writer.nodes(
                        (0..<20_000).map { i in
                            PBFNode(
                                id: Int64(batch * 20_000 + i + 1),
                                lat: 45 + Double(i) * 1e-5,
                                lon: 33,
                                tags: [("name", "node \(batch)-\(i)")]
                            )
                        }
                    )
                }
            },
            file: url
        )
        XCTAssertEqual(out.nodes.count, 240_000)
        XCTAssertEqual(out.nodes.last?.id, 240_000)
    }

    func testAnEmptyBatchOfRunsWritesNothing() throws {
        let nothing = try bytes("a.pbf") { _ in }
        XCTAssertEqual(try bytes("b.pbf") { $0.nodes(runs: [(NodeRun(), 0..<0)]) }, nothing)
        XCTAssertEqual(try bytes("c.pbf") { $0.ways(runs: [(WayRun(), 0..<0)]) }, nothing)
    }
}

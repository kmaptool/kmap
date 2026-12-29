import XCTest

@testable import kmap

final class ExtractJobTests: XCTestCase {
    func testADatedFileStandsInForABrokenAlias() throws {
        let latest = try XCTUnwrap(URL(string: "https://kmap.invalid/here-latest.osm.pbf"))
        let dated = try XCTUnwrap(URL(string: "https://kmap.invalid/here-261201.osm.pbf")), log = Log()
        let info = RemoteInfo(finalURL: dated, size: 5, ranges: .promised, lastModified: "then")
        var job = job(latest)
        job.adopt(
            ExtractProbe(source: ExtractSource(url: dated, info: info, standIn: "here-261201.osm.pbf")),
            server: ServerRecord(),
            log: log
        )
        job.expected?.cancel()
        XCTAssertEqual(job.source, dated)
        XCTAssertEqual(job.remote?.size, 5)
        XCTAssertTrue(log.snapshot().contains { $0.severity == .warn && $0.text.contains("taking here-261201") })
    }

    func testWhyThereIsNoAnswerIsKept() throws {
        let latest = try XCTUnwrap(URL(string: "https://kmap.invalid/here-latest.osm.pbf"))
        var job = job(latest)
        job.adopt(ExtractProbe(refused: "no route"), server: ServerRecord(), log: Log())
        XCTAssertEqual(job.source, latest)
        XCTAssertEqual(job.unreachable, "no route")
        XCTAssertNil(job.remote)
        XCTAssertNotNil(job.expected)
        job.expected?.cancel()
    }

    func testNoChecksumIsAskedOfAServerGivenUp() throws {
        let latest = try XCTUnwrap(URL(string: "https://kmap.invalid/here-latest.osm.pbf"))
        var job = job(latest)
        let server = ServerRecord()
        server.wasSilent(latest)
        job.adopt(ExtractProbe(refused: "no route"), server: server, log: Log())
        XCTAssertNil(job.expected)
        XCTAssertNotNil(job.checksumURL, "asked once the file has come")
    }

    private func job(_ latest: URL) -> ExtractJob {
        ExtractJob(
            region: Region(id: "here", name: "Here", parentID: nil, pbfURL: latest, bbox: .empty, boxes: []),
            source: latest,
            destination: URL(fileURLWithPath: "/cache/here.osm.pbf"),
            label: "",
            part: { $0 },
            bytesAfter: 0
        )
    }
}

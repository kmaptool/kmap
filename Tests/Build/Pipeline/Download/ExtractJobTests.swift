import XCTest

@testable import kmap

final class ExtractJobTests: XCTestCase {
    func testADatedFileStandsInForABrokenAlias() throws {
        let latest = try XCTUnwrap(URL(string: "https://kmap.invalid/here-latest.osm.pbf"))
        let dated = try XCTUnwrap(URL(string: "https://kmap.invalid/here-261201.osm.pbf")), log = Log()
        let info = Downloader.RemoteInfo(finalURL: dated, size: 5, acceptsRanges: true, lastModified: "then")
        var job = job(latest)
        job.adopt(
            ExtractProbe(source: ExtractSource(url: dated, md5: nil, info: info, standIn: "here-261201.osm.pbf")),
            log: log
        )
        XCTAssertEqual(job.source, dated)
        XCTAssertEqual(job.remote?.size, 5)
        XCTAssertTrue(log.snapshot().contains { $0.severity == .warn && $0.text.contains("taking here-261201") })
    }

    func testWhyThereIsNoAnswerIsKept() throws {
        let latest = try XCTUnwrap(URL(string: "https://kmap.invalid/here-latest.osm.pbf"))
        var job = job(latest)
        job.adopt(ExtractProbe(refused: "no route"), log: Log())
        XCTAssertEqual(job.source, latest)
        XCTAssertEqual(job.unreachable, "no route")
        XCTAssertNil(job.remote)
        job.expected?.cancel()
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

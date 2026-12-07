#if !os(Windows)
import XCTest

@testable import kmap

final class TifDownloadTests: XCTestCase {
    private let body = Data((0..<50_000).map { UInt8(truncatingIfNeeded: $0) })
    private let cells: [(lat: Int, lon: Int)] = [(44, 34), (44, 35), (45, 34)]
    private let asked = Counter()

    func testATileThatIsNotThereIsOpenSea() async throws {
        let source = try source(), build = PipelineFixture.context()
        let absent = try await TifDownload(context: build, source: source, listed: false).run(cells, report: .silent)
        XCTAssertEqual(absent, 1)
        XCTAssertEqual(try Data(contentsOf: source.downloadedTif(lat: 44, lon: 34)), body)
        XCTAssertEqual(try Data(contentsOf: source.downloadedTif(lat: 45, lon: 34)), body)
        XCTAssertFalse(build.log.snapshot().contains { $0.text.contains("N44E035") })
    }

    func testARefusedTileOfTheSourcesOwnListIsNotSea() async throws {
        let source = try source(), build = PipelineFixture.context()
        let absent = try await TifDownload(context: build, source: source, listed: true).run(cells, report: .silent)
        XCTAssertEqual(absent, 0)
        XCTAssertTrue(build.log.snapshot().contains { $0.text.hasPrefix("N44E035: the source lists it but refused") })
    }

    /// Another kmap may bring it while this one waits.
    func testATileThatIsThereIsNotAskedFor() async throws {
        let source = try source()
        try FileTools.write(Data("here".utf8), to: source.downloadedTif(lat: 44, lon: 34))
        _ = try await TifDownload(context: PipelineFixture.context(), source: source, listed: false)
            .run([(44, 34)], report: .silent)
        XCTAssertEqual(asked.value, 0)
        XCTAssertEqual(try Data(contentsOf: source.downloadedTif(lat: 44, lon: 34)), Data("here".utf8))
    }

    /// To be in the cache is the mark of a whole file.
    func testNothingHalfMadeStaysBeside() async throws {
        let source = try source()
        _ = try await TifDownload(context: PipelineFixture.context(), source: source, listed: false)
            .run(cells, report: .silent)
        XCTAssertEqual(
            Set(FileTools.contents(of: source.tifCacheDirectory).map(\.lastPathComponent)),
            ["N44E034.tif", "N45E034.tif"]
        )
    }

    /// N44E035 is not there.
    private func source() throws -> TifTestSource {
        let (body, asked) = (body, asked)
        let server = try LoopbackServer { request in
            if request.method != "HEAD" { asked.increment() }
            guard !request.path.contains("N44E035") else {
                return .init(status: 404, headers: [("Content-Length", "0")])
            }
            let headers = [("Content-Length", "\(body.count)")]
            return .init(status: 200, headers: headers, body: request.method == "HEAD" ? Data() : body)
        }
        let source = TifTestSource(server: server)
        Paths.ensure(source.tifCacheDirectory)
        addTeardownBlock {
            server.stop()
            FileTools.removeIfPresent(source.tifCacheDirectory)
        }
        return source
    }
}
#endif

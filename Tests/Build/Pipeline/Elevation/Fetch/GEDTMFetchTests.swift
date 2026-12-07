#if !os(Windows)
import XCTest

@testable import kmap

final class GEDTMFetchTests: ReliefTestCase {
    private let asked = Counter()
    private var source: GEDTM30!

    override func setUpWithError() throws {
        try super.setUpWithError()
        try serve(GEDTMFixture.file())
    }

    func testTheTilesUnderACellAreFetchedConvertedAndLetGo() async throws {
        let build = try await fetch(last: true)
        XCTAssertEqual(FileTools.size(of: source.cachedTile(lat: 44, lon: 10)), 18)
        XCTAssertEqual(chunks(), [])
        XCTAssertEqual(build.board.status(of: .elevation), .done)
        let before = asked.value
        _ = try await fetch()
        XCTAssertEqual(asked.value, before, "not even the index")
    }

    /// The index is read again, the tiles are not.
    func testTheTilesOfACellThatFailedAreKept() async throws {
        try XCTSkipIf(getuid() == 0, "rights do not stop root")
        _ = try await fetch()
        let whole = asked.value, tile = source.cachedTile(lat: 44, lon: 10), folder = source.cacheDirectory
        try FileManager.default.removeItem(at: tile)
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: folder.path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: folder.path) }
        let build = try await fetch()
        XCTAssertTrue(build.log.snapshot().contains { $0.text.contains("could not be converted") })
        let kept = chunks().count
        XCTAssertGreaterThan(kept, 0)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: folder.path)
        let before = asked.value
        _ = try await fetch()
        XCTAssertLessThanOrEqual(asked.value - before, whole - kept)
        XCTAssertTrue(FileTools.exists(tile))
        XCTAssertEqual(chunks(), [])
    }

    /// Or every build would ask for it again.
    func testACellWithNothingInItIsRemembered() async throws {
        try serve(GEDTMFixture.file(sea: true))
        let sea = try await fetch()
        XCTAssertTrue(FileTools.exists(source.seaMark(lat: 44, lon: 10)))
        XCTAssertTrue(sea.log.snapshot().contains { $0.text.contains("1 open sea") })
        let outside = try await fetch(lon: 50)
        XCTAssertTrue(FileTools.exists(source.outsideMark(lat: 44, lon: 50)))
        XCTAssertTrue(outside.log.snapshot().contains { $0.text.contains("1 cell(s) lie outside") })
    }

    private func serve(_ file: Data) throws {
        let asked = asked
        let server = try LoopbackServer { request in
            asked.increment()
            return .serving(file, to: request)
        }
        source = GEDTM30(url: server.url("/gedtm.tif"))
        source.nodes = 3
        addTeardownBlock { [source] in
            server.stop()
            if let source { FileTools.removeIfPresent(source.chunkDirectory) }
        }
    }

    private func fetch(last: Bool = false, lon: Double = 10) async throws -> BuildContext {
        let box = BBox(minLon: lon + 0.2, minLat: 44.2, maxLon: lon + 0.8, maxLat: 44.8)
        var recipe = context("gedtm1").recipe
        recipe.region = Region(id: "test/ged", name: "Ged", parentID: nil, pbfURL: nil, bbox: box, boxes: [box])
        let build = PipelineFixture.context(recipe), relief = Relief(recipe)
        build.board.set(.elevation, .running)
        try await GEDTMFetch(
            context: build,
            relief: relief,
            progress: ElevationProgress(context: build, relief: relief, extractBytes: 0),
            source: source
        )
        .run(last: last, report: .silent)
        return build
    }

    private func chunks() -> [URL] { FileTools.contents(of: source.chunkDirectory) }
}
#endif

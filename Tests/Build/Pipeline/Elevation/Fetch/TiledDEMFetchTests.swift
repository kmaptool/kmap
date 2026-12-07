import XCTest

@testable import kmap

final class TiledDEMFetchTests: ReliefTestCase {
    func testASourceWithNothingLeftSpeaksOnlyInTheDetailedLog() throws {
        try plant("COP1", ["N44E034", "N44E035", "N45E034", "N45E035"])
        let build = context("copernicus1,fabdem1", log: Log(showing: .debug))
        try fetch(try XCTUnwrap(DEMSources.tiled("fabdem1")), build)
        let said = build.log.snapshot()
        XCTAssertEqual(said.filter { $0.text.hasPrefix("nothing left") }.map(\.severity), [.debug])
        XCTAssertEqual(said.filter { $0.severity > .debug }.map(\.text), [])
    }

    /// Kept, it would fail every later build.
    func testATileThatWillNotReadIsLetGoToBeFetchedAgain() throws {
        let copernicus = try XCTUnwrap(DEMSources.tiled("copernicus1")), build = context()
        let files = try unreadable(copernicus)
        try fetch(copernicus, build)
        XCTAssertEqual(files.filter(FileTools.exists), [])
        let said = build.log.snapshot().map(\.text)
        XCTAssertTrue(said.contains { $0.contains("fetched again on the next build") }, "\(said)")
    }

    /// An earlier one leaves the gaps to the next.
    func testOnlyTheLastSourceWithNothingOnHandEndsTheBuild() throws {
        let copernicus = try XCTUnwrap(DEMSources.tiled("copernicus1"))
        _ = try unreadable(copernicus)
        XCTAssertThrowsError(try fetch(copernicus, context(), last: true)) {
            guard case BuildError.noElevationTiles = $0 else { return XCTFail("\($0)") }
        }
        _ = try unreadable(copernicus)
        try plant("VIEW1", ["N44E034"])
        XCTAssertNoThrow(try fetch(copernicus, context(), last: true))
    }

    func testTheLastSourceEndsTheDownload() throws {
        let copernicus = try XCTUnwrap(DEMSources.tiled("copernicus1"))
        _ = try unreadable(copernicus)
        try plant("VIEW1", ["N44E034"])
        for last in [false, true] {
            let build = context()
            build.board.set(.elevation, .running)
            if !last { _ = try unreadable(copernicus) }
            try fetch(copernicus, build, last: last)
            XCTAssertEqual(build.board.status(of: .elevation) == .running, !last)
            _ = try unreadable(copernicus)
        }
    }

    private func fetch(_ source: any DEMTileSource, _ build: BuildContext, last: Bool = false) throws {
        func run(_ source: some DEMTileSource) throws { try fetch(each: source, build, last: last) }
        try run(source)
    }

    private func fetch(each source: some DEMTileSource, _ build: BuildContext, last: Bool) throws {
        let relief = Relief(build.recipe)
        let progress = ElevationProgress(context: build, relief: relief, extractBytes: 0)
        try blocking {
            try await TiledDEMFetch(
                context: build,
                relief: relief,
                progress: progress,
                lists: DEMTileLists(),
                source: source
            )
            .run(last: last, report: .silent)
        }
    }

    private func unreadable(_ source: any DEMTileSource) throws -> [URL] {
        Paths.ensure(source.tifCacheDirectory)
        addTeardownBlock { FileTools.removeIfPresent(source.tifCacheDirectory) }
        let files = [(44, 34), (44, 35), (45, 34), (45, 35)].map { source.downloadedTif(lat: $0.0, lon: $0.1) }
        for file in files { try FileTools.write(Data("not a tiff".utf8), to: file) }
        return files
    }
}

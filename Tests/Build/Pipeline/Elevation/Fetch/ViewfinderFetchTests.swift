import XCTest

@testable import kmap

final class ViewfinderFetchTests: ReliefTestCase {
    /// In no archive kept here.
    private let sea = "S10W140"

    func testViewfinderFetchesWhereAnArchiveIsFirstToOffer() {
        XCTAssertTrue(ViewfinderFetch.fetches(sea, resolutions: [1, 3]) { $0 == 3 })
        XCTAssertFalse(ViewfinderFetch.fetches(sea, resolutions: [1, 3]) { _ in false })
        XCTAssertFalse(ViewfinderFetch.fetches(sea, resolutions: []) { _ in true })
    }

    #if !os(Windows)
    func testACellInNoArchiveIsSea() async throws {
        let build = try await fetch(claimed: [sea])
        XCTAssertTrue(said(build).contains("Viewfinder: 0/4 tile(s) in the cache, 4 not published (open sea)"))
    }

    func testAnArchiveOutOfReachIsNotSea() async throws {
        try plant("VIEW3", "N44E035", side: 1201) { _, _ in 5 }
        let build = try await fetch(claimed: ["N44E034", "N44E035"])
        XCTAssertTrue(said(build).contains("Viewfinder: 1/4 tile(s) in the cache, 2 not published (open sea)"))
        XCTAssertTrue(said(build).contains { $0.hasPrefix("Viewfinder: 1 tile(s) could not be had (N44E034)") })
    }

    /// The build would end with no relief and say it succeeded.
    func testWithNoTileAtAllTheFailureIsThrown() async throws {
        do {
            _ = try await fetch(claimed: ["N44E034"])
            XCTFail("no relief, and no failure")
        } catch {
            guard case ViewfinderTrouble.unreachable = error else { return XCTFail("\(error)") }
        }
    }

    func testAStopIsNotSea() async throws {
        let run = Task { [self] in
            withUnsafeCurrentTask { $0?.cancel() }
            return try await fetch(claimed: ["N44E034", "N44E035", "N45E034", "N45E035"])
        }
        switch try await settled(run, "the stopped fetch") {
        case .success: XCTFail("went on after a stop")
        case .failure(let error): XCTAssertTrue(error is CancellationError, "\(error)")
        }
    }

    private func fetch(claimed cells: [String]) async throws -> BuildContext {
        let server = try LoopbackServer { _ in .init(status: 404, headers: [("Content-Length", "0")]) }
        defer { server.stop() }
        Paths.ensure(Paths.hgtCache)
        try ViewfinderDEM.Index(entries: [server.url("/K36.zip").absoluteString: cells])
            .save(to: ViewfinderDEM.indexFile(3), resolution: 3)
        let build = context("view3"), relief = Relief(build.recipe)
        try await ViewfinderFetch(
            context: build,
            relief: relief,
            progress: ElevationProgress(context: build, relief: relief, extractBytes: 0),
            resolutions: [3]
        )
        .run(last: true, report: .silent)
        return build
    }

    private func said(_ build: BuildContext) -> [String] { build.log.snapshot().map(\.text) }
    #endif
}

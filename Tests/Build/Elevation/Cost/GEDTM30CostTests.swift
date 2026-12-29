#if !os(Windows)
import XCTest

@testable import kmap

final class GEDTM30CostTests: ReliefTestCase {
    private var source: GEDTM30!
    private let file = GEDTMFixture.file()

    override func setUpWithError() throws {
        try super.setUpWithError()
        let file = file
        let server = try LoopbackServer { .serving(file, to: $0) }
        source = GEDTM30(url: server.url("/gedtm.tif"))
        addTeardownBlock { [source] in
            server.stop()
            if let source { FileTools.removeIfPresent(source.chunks.directory) }
        }
    }

    private func spans() async throws -> [GEDTM30Span] {
        Array(try await GEDTM30Index(GEDTMFile(file)).spans(of: Set(0..<16)).values)
    }

    func testTheTilesNotYetDownloadedArePaidFor() async throws {
        let spans = try await spans(), whole = spans.reduce(Int64(0)) { $0 + Int64($1.count) }
        let cost = GEDTM30Cost(source: source), cells = [cell(44, 10), cell(44, 50)]
        let all = await cost.cost(of: cells)
        XCTAssertEqual(all.size, DownloadSize(bytes: whole, isExact: true, asked: 0))
        XCTAssertEqual(all.claimed, [cell(44, 10)], "the raster ends before 50 E")
        XCTAssertEqual(all.published, 1)
        Folders.ensure(source.chunks.directory)
        try FileTools.write(Data(count: spans[0].count), to: source.chunks.file(spans[0]))
        let rest = await cost.cost(of: cells)
        XCTAssertEqual(rest.size?.bytes, whole - Int64(spans[0].count))
        let none = await cost.cost(of: [cell(44, 50)])
        XCTAssertEqual(none.size, .zero)
    }

    /// The build requests it from the next source.
    func testACellOfEmptyTilesIsNotClaimed() async throws {
        let sea = GEDTMFixture.file(isEmpty: true)
        let server = try LoopbackServer { .serving(sea, to: $0) }
        defer { server.stop() }
        let cost = await GEDTM30Cost(source: GEDTM30(url: server.url("/sea.tif"))).cost(of: [cell(44, 10)])
        XCTAssertEqual(cost.claimed, [])
        XCTAssertEqual(cost.size, .zero)
    }

    /// The source is available, and another try will not help.
    func testAFileThatDoesNotReadIsNoSilence() async throws {
        let page = Data(String(repeating: "<html>sign in</html>", count: 100).utf8)
        let server = try LoopbackServer { .serving(page, to: $0) }
        defer { server.stop() }
        let unreadable = await GEDTM30Cost(source: GEDTM30(url: server.url("/page.tif"))).cost(of: [cell(44, 10)])
        XCTAssertEqual(unreadable.note, t("size not measured: the response of the source was not recognised"))
        XCTAssertNil(unreadable.size)
        let gone = try LoopbackServer { _ in .init(status: 404, headers: [("Content-Length", "0")]) }
        defer { gone.stop() }
        let silent = await GEDTM30Cost(source: GEDTM30(url: gone.url("/gone.tif"))).cost(of: [cell(44, 10)])
        XCTAssertEqual(silent.note, t("the source did not answer, so this is unmeasured"))
    }

    func testAMarkedCellIsNotAskedFor() throws {
        let cost = GEDTM30Cost(source: source)
        XCTAssertFalse(cost.hasNothing(for: cell(44, 10)) || cost.holds(cell(44, 10)))
        Folders.ensure(source.cacheDirectory)
        try source.marks.leaveSea(cell(44, 10))
        XCTAssertTrue(cost.hasNothing(for: cell(44, 10)))
        try FileTools.write(Data(count: source.grid.bytes), to: source.cachedTile(cell(44, 11)))
        XCTAssertTrue(cost.holds(cell(44, 11)))
    }

    /// It is requested from the next source.
    func testAMarkedCellIsNotWanted() async throws {
        let marked = cell(44, 34), marks = GEDTM30.v12.marks
        Folders.ensure(marks.directory)
        try marks.leaveOutside(marked)
        defer { FileTools.removeIfPresent(marks.outside(marked)) }
        let cost = ElevationCost(
            sizes: DownloadSizes { _ in 1 },
            tileList: { _ in [marked] },
            viewfinderIndex: { _ in nil }
        )
        let estimates = await cost.estimate(DEMSourceList("gedtm1,copernicus1"), cells: [marked])
        XCTAssertEqual(estimates.map(\.wanted), [0, 1])
    }
}
#endif

import XCTest

@testable import kmap

final class TiledCostTests: ReliefTestCase {
    private let source = CopernicusDEM.glo30

    /// It is paid for already.
    func testADownloadNotYetConvertedIsHeld() throws {
        let cost = TiledCost(source: source, sizes: DownloadSizes { _ in 1 }, list: { nil })
        XCTAssertFalse(cost.holds(cell(44, 34)))
        Folders.ensure(source.tifCacheDirectory)
        addTeardownBlock { [source] in FileTools.removeIfPresent(source.tifCacheDirectory) }
        try FileTools.write(Data(), to: source.downloadedTif(cell(44, 34)))
        XCTAssertTrue(cost.holds(cell(44, 34)))
        try plant("COP1", ["N44E035"])
        XCTAssertTrue(cost.holds(cell(44, 35)))
    }

    /// Towards the pole there are fewer tiles. In the given order a sample would be of 1 parallel.
    func testASampleIsSpreadOverTheLatitudes() async {
        let cells = (0..<16).flatMap { lon in (0..<10).map { cell(10 * $0 - 50, lon) } }
        let source = source, bytes = Dictionary(uniqueKeysWithValues: cells.map { (source.tileURL($0), $0.lat + 51) })
        let sizes = DownloadSizes { url in Int64(bytes[url] ?? 0) }
        let cost = await TiledCost(source: source, sizes: sizes, list: { Set(cells) }).cost(of: cells)
        let whole = cells.reduce(0) { $0 + $1.lat + 51 }
        XCTAssertEqual(Double(cost.size?.bytes ?? 0), Double(whole), accuracy: Double(whole) / 10)
    }

    /// A cell in the cache of a source is not requested from the next.
    func testACachedCellIsNotAskedOfTheNextSource() async throws {
        try plant("COP1", ["N44E034"])
        let wanted = [cell(44, 34), cell(44, 35)]
        let cost = ElevationCost(sizes: DownloadSizes { _ in 1 }, tileList: { _ in [] }, viewfinderIndex: { _ in nil })
        let estimates = await cost.estimate(DEMSourceList("copernicus1,fabdem1"), cells: wanted)
        XCTAssertEqual(estimates.map(\.cached), [1, 0])
        XCTAssertEqual(estimates.map(\.wanted), [1, 1])
    }

    func testACellHeldBy2SourcesIsHeldOnce() async throws {
        try plant("COP1", ["N44E034"])
        try plant("COP3", ["N44E034", "N44E035"])
        let cost = ElevationCost(sizes: DownloadSizes { _ in 1 }, tileList: { _ in [] }, viewfinderIndex: { _ in nil })
        let estimates = await cost.estimate(
            DEMSourceList("copernicus1,copernicus3"),
            cells: cells("N44E034", "N44E035")
        )
        XCTAssertEqual(estimates.map(\.held), [1, 2])
    }
}

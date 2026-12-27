import XCTest

@testable import kmap

final class ElevationCostTests: XCTestCase {
    /// In the Pacific, where no cache has a tile.
    private let cells = [cell(-9, -140), cell(-9, -139), cell(-10, -140), cell(-10, -139)]

    private func cost(
        bytes: Int64 = 10,
        lists: [String: Set<DegreeCell>] = [:],
        zones: [String: [String]]? = nil
    ) -> ElevationCost {
        ElevationCost(
            sizes: DownloadSizes { _ in bytes },
            tileList: { lists[$0.sourceID] },
            viewfinderIndex: { _ in zones.map { ViewfinderIndex(entries: $0) } }
        )
    }

    /// Open sea for both has no price.
    func testASourceIsAskedForWhatThoseBeforeItLack() async {
        let cost = cost(lists: [
            "copernicus1": [cells[0], cells[1]], "copernicus3": [cells[0], cells[1], cells[2]]
        ])
        let estimates = await cost.estimate(DEMSourceList("copernicus1,copernicus3"), cells: cells)
        XCTAssertEqual(estimates.map(\.source), ["copernicus1", "copernicus3"])
        XCTAssertEqual(estimates.map(\.cells), [4, 4])
        XCTAssertEqual(estimates.map(\.wanted), [4, 2])
        XCTAssertEqual(estimates.map(\.published), [2, 1])
        XCTAssertEqual(estimates.map(\.bytes), [20, 10])
        XCTAssertEqual(estimates.map(\.exact), [true, true])
        XCTAssertEqual(estimates.map(\.note), [nil, nil])
    }

    func testASourceWithNothingForTheCellsCostsNothing() async throws {
        let estimates = await cost(lists: ["copernicus1": []]).estimate(DEMSourceList("copernicus1"), cells: cells)
        let estimate = try XCTUnwrap(estimates.first)
        XCTAssertEqual(estimate.bytes, 0)
        XCTAssertEqual(estimate.published, 0)
        XCTAssertEqual(estimate.sampled, 0)
        XCTAssertNotNil(estimate.note)
    }

    /// All of them are requested from the next source too.
    func testWithoutAListTheCostIsAGuess() async throws {
        let estimates = await cost(lists: ["copernicus3": [cells[0]]])
            .estimate(DEMSourceList("copernicus1,copernicus3"), cells: cells)
        XCTAssertEqual(estimates.map(\.bytes), [40, 10])
        XCTAssertEqual(estimates.map(\.published), [4, 1])
        XCTAssertEqual(estimates.map(\.exact), [false, true])
        XCTAssertNotNil(estimates[0].note)
    }

    func testAnArchiveIsCountedOnce() async throws {
        let zone = ["https://example.org/zone.zip": ["S09W140", "S09W139", "S10W140"]]
        let alone = await cost(bytes: 500, zones: zone).estimate(DEMSourceList("view1"), cells: cells)
        XCTAssertEqual(alone.map(\.archives), [1])
        XCTAssertEqual(alone.map(\.bytes), [500])
        XCTAssertEqual(alone.map(\.published), [3])
        let after = await cost(bytes: 500, lists: ["copernicus1": [cells[0], cells[1]]], zones: zone)
            .estimate(DEMSourceList("copernicus1,view1"), cells: cells)
        XCTAssertEqual(after.map(\.published), [2, 1])
        XCTAssertEqual(after.map(\.archives), [0, 1])
    }

    /// As the build does: a cell of an archive already requested costs nothing.
    func testAnArchiveThatIsFetchedAnywayIsPreferred() async {
        let zones = [
            "https://example.org/north.zip": ["S09W140"], "https://example.org/zone.zip": ["S10W140", "S09W140"]
        ]
        let cost = cost(bytes: 500, zones: zones)
        let south = await cost.estimate(DEMSourceList("view3"), cells: [cells[2], cells[0]])
        XCTAssertEqual(south.map(\.archives), [1])
        let north = await cost.estimate(DEMSourceList("view3"), cells: [cells[0], cells[2]])
        XCTAssertEqual(north.map(\.archives), [2])
    }

    func testViewfinderWithoutItsIndexIsNotMeasured() async {
        let estimates = await cost().estimate(DEMSourceList("view3"), cells: cells)
        XCTAssertEqual(estimates.map(\.bytes), [nil])
        XCTAssertEqual(estimates.map(\.exact), [false])
        XCTAssertNotNil(estimates.first?.note)
    }

    func testNoCellsAndNoSourceHaveNoEstimate() async {
        let none = await cost().estimate(DEMSourceList("copernicus1"), cells: [])
        XCTAssertEqual(none, [])
        let unknown = await cost(lists: ["copernicus1": []])
            .estimate(DEMSourceList("copernicus1,srtm1,view2"), cells: cells)
        XCTAssertEqual(unknown.map(\.source), ["copernicus1"])
    }

    /// A server may report any number.
    func testATotalPastTheLargestNumberIsTheLargest() async {
        let cost = cost(bytes: .max / 2 + 1, lists: ["copernicus1": [cells[0]], "copernicus3": [cells[1]]])
        let estimates = await cost.estimate(DEMSourceList("copernicus1,copernicus3"), cells: cells)
        let total = ElevationEstimate.total(of: estimates)
        XCTAssertEqual(total.bytes, .max)
        XCTAssertTrue(total.isWhole)
    }

    func testATotalWithoutTheSizeOfASourceIsNotWhole() async {
        let estimates = await cost(lists: ["copernicus1": [cells[0]]])
            .estimate(DEMSourceList("copernicus1,view3"), cells: cells)
        let total = ElevationEstimate.total(of: estimates)
        XCTAssertEqual(total.bytes, 10)
        XCTAssertFalse(total.isWhole)
    }
}

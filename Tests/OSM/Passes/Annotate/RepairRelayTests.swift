import XCTest

@testable import kmap

final class RepairRelayTests: XCTestCase {
    private func repairs(_ end: Int64) -> RegionRepairs {
        RegionRepairs(
            changes: [RepairChange(end: end)],
            judged: [end]
        )
    }

    /// The third is done first, and the second has failed.
    func testEachRegionHasTheRepairsOfAllBeforeIt() {
        let relay = RepairRelay(order: [0, 1, 2, 3])
        relay.finish(2, with: repairs(3))
        relay.finish(1, with: RegionRepairs())
        XCTAssertNil(relay.before(0))
        XCTAssertTrue((1...3).allSatisfy { relay.before($0)?.opened == nil })
        relay.finish(0, with: repairs(1))
        XCTAssertEqual((1...3).map { relay.before($0)?.opened?.changes.map(\.end) }, [[1], [1], [1, 3]])
        XCTAssertEqual((1...3).map { relay.before($0)?.opened?.judged }, [[1], [1], [1, 3]])
    }

    func testTheRepairsAreInTheOrderOfThePlans() {
        let relay = RepairRelay(order: [2, 0, 1])
        XCTAssertEqual((0...2).map(relay.hasNext), [true, false, true])
        for region in 0...2 { relay.finish(region, with: repairs(Int64(region))) }
        XCTAssertNil(relay.before(2))
        XCTAssertEqual(relay.before(0)?.opened?.changes.map(\.end), [2])
        XCTAssertEqual(relay.before(1)?.opened?.changes.map(\.end), [2, 0])
        XCTAssertEqual(relay.all.changes.map(\.end), [2, 0, 1])
    }

    /// They are looked up by halves.
    func testTheJudgedOfSeveralRegionsAreSorted() {
        let relay = RepairRelay(order: [0, 1, 2])
        relay.finish(0, with: RegionRepairs(judged: [5, 9]))
        relay.finish(1, with: RegionRepairs(judged: [2, 5, 7]))
        XCTAssertEqual(relay.before(2)?.opened?.judged, [2, 5, 7, 9])
    }
}

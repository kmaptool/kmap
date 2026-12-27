import XCTest

@testable import kmap

final class RepairPlanTests: XCTestCase {
    func testVerdictsAreListedByCountThenByName() {
        var plan = RepairPlan()
        plan.counts = [.sameNode: 1, .joined: 5, .alongside: 5, .deadEnd: 1]
        XCTAssertEqual(plan.verdicts.map(\.verdict), [.joined, .alongside, .deadEnd, .sameNode])
    }

    func testChainsOfMergesLeadToTheLastNode() {
        var plan = RepairPlan()
        plan.merges = [1: 2, 2: 3, 5: 6]
        XCTAssertEqual([1, 2, 3, 5, 7].map(plan.standing), [3, 3, 3, 6, 7])
        plan.finish()
        XCTAssertEqual(plan.merges, [1: 3, 2: 3, 5: 6])
    }

    /// The nodes that are new in an extract are of its own repairs.
    func testARepairOfAnotherRegionOnlyChangesNodes() {
        var plan = RepairPlan(), change = RepairChange(end: 1)
        change.move = (node: 1, lat: 45, lon: 33)
        change.merge = RepairMerge(gone: 2, kept: 1, isBarrier: false, ways: [[1, 5], [2, 6]])
        change.landing = (node: 9, lat: 45, lon: 33)
        let insert = WayInsert(9, at: 0, of: [3, 4], place: .at(0.5))
        change.inserts = [(7, insert, 45, 33), (8, insert, 45, 33)]
        plan.apply(change)
        XCTAssertNotNil(plan.moves[1])
        XCTAssertEqual(plan.merges, [2: 1])
        XCTAssertTrue(plan.changes.isEmpty && plan.landings.isEmpty)
        plan.record(change)
        XCTAssertEqual(plan.landings.map(\.node), [9])
        XCTAssertEqual(plan.wayInserts.mapValues { $0.map(\.node) }, [7: [9], 8: [9]])
    }

    func testPlacesPast180ComeBackIntoTheRange() throws {
        var plan = RepairPlan(), lengthened = RepairChange(end: 1), linked = RepairChange(end: 2)
        lengthened.move = (node: 1, lat: -16, lon: 180.5)
        lengthened.landing = (node: 3, lat: -16, lon: 181)
        lengthened.inserts = [(7, WayInsert(3, at: 0, of: [5, 6], place: .at(0.5)), -16, 181)]
        linked.move = (node: 2, lat: -16, lon: 179.5)
        linked.bridge = RepairBridge(
            node: 4,
            lat: -16,
            lon: 180.25,
            end: 1,
            word: "kerb",
            height: .nan,
            length: 3,
            middle: (-16, 180.125)
        )
        for change in [lengthened, linked] {
            plan.apply(change)
            plan.record(change)
        }
        plan.finish()
        XCTAssertEqual(plan.moves[1]?.lon, -179.5)
        XCTAssertEqual(plan.moves[2]?.lon, 179.5)
        XCTAssertEqual(plan.landings[0].lon, -179)
        XCTAssertEqual(plan.bridges[0].lon, -179.75)
        XCTAssertEqual(plan.bridges[0].middle.lon, -179.875)
        XCTAssertEqual(plan.changes[0].move?.lon, -179.5, "for the next region")
        XCTAssertEqual(plan.changes[0].inserts[0].lon, -179)
    }
}

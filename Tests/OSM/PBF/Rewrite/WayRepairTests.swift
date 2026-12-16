import XCTest

@testable import kmap

final class WayRepairTests: XCTestCase {
    private let road = [("highway", "track")]

    private func refs(of ways: [PBFWay], _ tables: RewriteTables) -> [[Int64]] {
        let run = WayRun(ways), repair = WayRepair(tables: tables)
        return run.rows.indices.map { repair.refs(of: run, $0) ?? Array(run.refs[run.refRange(at: $0)]) }
    }

    func testAWayWithoutChangesHasNone() {
        let run = WayRun([PBFWay(id: 1, refs: [10, 20], tags: road)])
        XCTAssertNil(WayRepair(tables: RewriteTables()).refs(of: run, 0))
        XCTAssertNil(WayRepair(tables: RewriteTables(merges: [30: 10])).refs(of: run, 0))
    }

    func testAnInsertedNodeFollowsItsMerge() {
        let tables = RewriteTables(
            merges: [7: 99],
            inserts: [1: [WayInsert(anchor: 10, occurrence: 0, along: 0.5, node: 7)]]
        )
        XCTAssertEqual(refs(of: [PBFWay(id: 1, refs: [10, 20], tags: [])], tables), [[10, 99, 20]])
    }

    func testAMergedNodeIsReplacedEverywhereInARoad() {
        let ways = [PBFWay(id: 1, refs: [10, 20, 10], tags: road)]
        XCTAssertEqual(refs(of: ways, RewriteTables(merges: [10: 99])), [[99, 20, 99]])
    }

    /// Otherwise a fence or a square is pinched.
    func testOnlyRoutesFollowAMerge() {
        let tags: [(String, String)] = [
            ("barrier", "gate"), ("highway", "track"), ("route", "ferry"), ("route", "bus"), ("man_made", "pier"),
            ("railway", "platform"), ("railway", "rail"), ("public_transport", "platform"), ("man_made", "jetty"),
            ("man_made", "breakwater")
        ]
        let ways = tags.enumerated().map { PBFWay(id: Int64($0 + 1), refs: [30, 20], tags: [$1]) }
        let merged = refs(of: ways, RewriteTables(merges: [20: 10]))
        XCTAssertEqual(merged.map { $0[1] }, [20, 10, 10, 20, 10, 10, 20, 10, 10, 20])
    }

    func testInsertsOfASegmentKeepTheDirectionOfTheWay() {
        let inserts: [WayInsert] = [
            WayInsert(anchor: 10, occurrence: 0, along: 0.3, node: 400),
            WayInsert(anchor: 20, occurrence: 0, along: 0.5, node: 500),
            WayInsert(anchor: 10, occurrence: 0, along: 0.7, node: 401)
        ]
        let ways = [PBFWay(id: 1, refs: [10, 20, 30], tags: [])]
        XCTAssertEqual(refs(of: ways, RewriteTables(inserts: [1: inserts])), [[10, 400, 401, 20, 500, 30]])
    }

    func testAnInsertFindsItsSegmentByNode() {
        let tables = RewriteTables(inserts: [1: [WayInsert(anchor: 20, occurrence: 0, along: 0.5, node: 500)]])
        XCTAssertEqual(refs(of: [PBFWay(id: 1, refs: [10, 20, 30], tags: [])], tables), [[10, 20, 500, 30]])
    }

    func testAnInsertAfterAMergedNodeFollowsTheMerge() {
        let tables = RewriteTables(
            merges: [20: 99],
            inserts: [1: [WayInsert(anchor: 20, occurrence: 0, along: 0.5, node: 500)]]
        )
        XCTAssertEqual(refs(of: [PBFWay(id: 1, refs: [10, 20, 30], tags: road)], tables), [[10, 99, 500, 30]])
    }

    func testAWayIsLengthenedAtItsStart() {
        let tables = RewriteTables(
            inserts: [1: [WayInsert(anchor: 10, occurrence: 0, along: RepairPlan.before, node: 5)]]
        )
        XCTAssertEqual(refs(of: [PBFWay(id: 1, refs: [10, 20], tags: road)], tables), [[5, 10, 20]])
    }

    func testAnInsertIntoAClosedWayGoesToTheRightOneOfItsEnds() {
        let ring = [PBFWay(id: 1, refs: [10, 20, 30, 10], tags: [])]
        let both = RewriteTables(inserts: [
            1: [
                WayInsert(anchor: 10, occurrence: 0, along: 0.5, node: 400),
                WayInsert(anchor: 30, occurrence: 0, along: 0.5, node: 500)
            ]
        ])
        XCTAssertEqual(refs(of: ring, both), [[10, 400, 20, 30, 500, 10]])
        let last = RewriteTables(inserts: [1: [WayInsert(anchor: 10, occurrence: 1, along: 0.5, node: 400)]])
        XCTAssertEqual(refs(of: ring, last), [[10, 20, 30, 10, 400]])
    }

    func testAnInsertAfterAMissingNodeIsLeftOut() {
        let tables = RewriteTables(inserts: [1: [WayInsert(anchor: 99, occurrence: 0, along: 0.5, node: 500)]])
        XCTAssertEqual(refs(of: [PBFWay(id: 1, refs: [10, 20], tags: [])], tables), [[10, 20]])
    }

    /// A node on the start of its segment.
    func testAnInsertAtTheVeryStartOfASegmentGoesAfterItsNode() {
        let tables = RewriteTables(inserts: [1: [WayInsert(anchor: 10, occurrence: 0, along: 0, node: 5)]])
        XCTAssertEqual(refs(of: [PBFWay(id: 1, refs: [10, 20], tags: road)], tables), [[10, 5, 20]])
    }

    /// A way that comes back to a node and goes on.
    func testTheInsertsOfASpurStayInTheirSegments() {
        let inserts = [
            WayInsert(anchor: 1, occurrence: 0, along: 0.2, node: 22),
            WayInsert(anchor: 1, occurrence: 1, along: 0.5, node: 20),
            WayInsert(anchor: 1, occurrence: 0, along: 0.6, node: 24)
        ]
        let ways = [PBFWay(id: 1, refs: [1, 2, 1, 3], tags: road)]
        XCTAssertEqual(refs(of: ways, RewriteTables(inserts: [1: inserts])), [[1, 22, 24, 2, 1, 20, 3]])
    }

    /// Nodes are added before and after the same one.
    func testAWayIsLengthenedAndJoinedAtItsStart() {
        let inserts = [
            WayInsert(anchor: 10, occurrence: 0, along: RepairPlan.before, node: 5),
            WayInsert(anchor: 10, occurrence: 0, along: 0.5, node: 6)
        ]
        let ways = [PBFWay(id: 1, refs: [10, 20], tags: road)]
        XCTAssertEqual(refs(of: ways, RewriteTables(inserts: [1: inserts])), [[5, 10, 6, 20]])
    }
}

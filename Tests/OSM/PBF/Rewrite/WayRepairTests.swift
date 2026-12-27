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
            inserts: [1: [WayInsert(7, at: 0, of: [10, 20], place: .at(0.5))]]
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

    /// The tags are of its multipolygon.
    func testAnOutlineOfARouteFollowsAMerge() {
        let ways = [1, 2].map { PBFWay(id: $0, refs: [30, 20], tags: [("source", "survey")]) }
        XCTAssertEqual(refs(of: ways, RewriteTables(merges: [20: 10], routeOutlines: [2])), [[30, 20], [30, 10]])
    }

    func testInsertsOfASegmentKeepTheDirectionOfTheWay() {
        let inserts: [WayInsert] = [
            WayInsert(400, at: 0, of: [10, 20, 30], place: .at(0.3)),
            WayInsert(500, at: 1, of: [10, 20, 30], place: .at(0.5)),
            WayInsert(401, at: 0, of: [10, 20, 30], place: .at(0.7))
        ]
        let ways = [PBFWay(id: 1, refs: [10, 20, 30], tags: [])]
        XCTAssertEqual(refs(of: ways, RewriteTables(inserts: [1: inserts])), [[10, 400, 401, 20, 500, 30]])
    }

    func testAnInsertFindsItsSegmentByNode() {
        let tables = RewriteTables(inserts: [1: [WayInsert(500, at: 1, of: [10, 20, 30], place: .at(0.5))]])
        XCTAssertEqual(refs(of: [PBFWay(id: 1, refs: [10, 20, 30], tags: [])], tables), [[10, 20, 500, 30]])
    }

    func testAnInsertAfterAMergedNodeFollowsTheMerge() {
        let tables = RewriteTables(
            merges: [20: 99],
            inserts: [1: [WayInsert(500, at: 1, of: [10, 20, 30], place: .at(0.5))]]
        )
        XCTAssertEqual(refs(of: [PBFWay(id: 1, refs: [10, 20, 30], tags: road)], tables), [[10, 99, 500, 30]])
    }

    func testAWayIsLengthenedAtItsStart() {
        let tables = RewriteTables(
            inserts: [1: [WayInsert(5, at: 0, of: [10, 20], place: .before)]]
        )
        XCTAssertEqual(refs(of: [PBFWay(id: 1, refs: [10, 20], tags: road)], tables), [[5, 10, 20]])
    }

    func testAnInsertIntoAClosedWayGoesToTheRightOneOfItsEnds() {
        let ring = [PBFWay(id: 1, refs: [10, 20, 30, 10], tags: [])]
        let both = RewriteTables(inserts: [
            1: [
                WayInsert(400, at: 0, of: [10, 20, 30, 10], place: .at(0.5)),
                WayInsert(500, at: 2, of: [10, 20, 30, 10], place: .at(0.5))
            ]
        ])
        XCTAssertEqual(refs(of: ring, both), [[10, 400, 20, 30, 500, 10]])
        let last = RewriteTables(inserts: [1: [WayInsert(400, at: 3, of: [10, 20, 30, 10], place: .at(0.5))]])
        XCTAssertEqual(refs(of: ring, last), [[10, 20, 30, 10, 400]])
    }

    /// The way of another day may have a node more or less, or go on past its end.
    func testAnInsertIntoASegmentThatTheCopyLacksIsLeftOut() {
        let old: ArraySlice<Int64> = [10, 20, 30]
        let inserts = [
            WayInsert(500, at: 0, of: old, place: .at(0.5)), WayInsert(501, at: 0, of: old, place: .before),
            WayInsert(502, at: 2, of: old, place: .at(1))
        ]
        func now(_ way: [Int64]) -> [Int64] {
            refs(of: [PBFWay(id: 1, refs: way, tags: [])], RewriteTables(inserts: [1: inserts]))[0]
        }
        XCTAssertEqual(now([10, 20, 30]), [501, 10, 500, 20, 30, 502])
        XCTAssertEqual(now([10, 15, 20, 30]), [501, 10, 15, 20, 30, 502])
        XCTAssertEqual(now([5, 10, 20, 30, 40]), [5, 10, 500, 20, 30, 40])
        XCTAssertEqual(now([30, 20, 10]), [30, 20, 10])
        XCTAssertEqual(now([15, 20]), [15, 20])
    }

    /// A node on the start of its segment.
    func testAnInsertAtTheVeryStartOfASegmentGoesAfterItsNode() {
        let tables = RewriteTables(inserts: [1: [WayInsert(5, at: 0, of: [10, 20], place: .at(0))]])
        XCTAssertEqual(refs(of: [PBFWay(id: 1, refs: [10, 20], tags: road)], tables), [[10, 5, 20]])
    }

    /// A way that comes back to a node and goes on.
    func testTheInsertsOfASpurStayInTheirSegments() {
        let inserts = [
            WayInsert(22, at: 0, of: [1, 2, 1, 3], place: .at(0.2)),
            WayInsert(20, at: 2, of: [1, 2, 1, 3], place: .at(0.5)),
            WayInsert(24, at: 0, of: [1, 2, 1, 3], place: .at(0.6))
        ]
        let ways = [PBFWay(id: 1, refs: [1, 2, 1, 3], tags: road)]
        XCTAssertEqual(refs(of: ways, RewriteTables(inserts: [1: inserts])), [[1, 22, 24, 2, 1, 20, 3]])
    }

    func testASegmentRunTwiceGetsTheNodeWhereItWasPlanned() {
        let way = PBFWay(id: 1, refs: [1, 2, 3, 1, 2], tags: road)
        for (at, wanted) in [(0, [1, 9, 2, 3, 1, 2]), (3, [1, 2, 3, 1, 9, 2])] as [(Int, [Int64])] {
            let insert = WayInsert(9, at: at, of: way.refs[...], place: .at(0.5))
            XCTAssertEqual(refs(of: [way], RewriteTables(inserts: [1: [insert]])), [wanted])
        }
    }

    /// Nodes are added before and after the same one.
    func testAWayIsLengthenedAndJoinedAtItsStart() {
        let inserts = [
            WayInsert(5, at: 0, of: [10, 20], place: .before),
            WayInsert(6, at: 0, of: [10, 20], place: .at(0.5))
        ]
        let ways = [PBFWay(id: 1, refs: [10, 20], tags: road)]
        XCTAssertEqual(refs(of: ways, RewriteTables(inserts: [1: inserts])), [[5, 10, 6, 20]])
    }

    func testNodesMergedSideBySideAreListedOnce() {
        let ways = [PBFWay(id: 1, refs: [10, 20, 30], tags: road)]
        XCTAssertEqual(refs(of: ways, RewriteTables(merges: [20: 10])), [[10, 30]])
    }
}

import XCTest

@testable import kmap

final class NodeSpreadTests: XCTestCase {
    /// Ways of 4 nodes, neighbours sharing 1, beside a node already in the builder.
    private func spread(ways: Int64) -> [Int64: Set<UInt16>] {
        var sets = TileSets(), extra = ExtraTilesBuilder()
        let names = [sets.intern([0, 1]), sets.intern([1, 2]), sets.intern([4])]
        var wayTiles: [Int64: Int32] = [:], refs: [Int64: [Int64]] = [:]
        for way in 0..<ways {
            wayTiles[way] = names[Int(way % 3)]
            refs[way] = (0..<4).map { way * 3 + $0 }
        }
        // Its nodes are in no file.
        if ways > 1 { wayTiles[-1] = names[0] }
        extra.add(5000, set: names[2])
        let built = NodeSpread.spread(wayTiles, refs: refs, adding: &extra, naming: &sets)
        var at = 0, out: [Int64: Set<UInt16>] = [:]
        for node in Int64(0)...5001 { out[node] = built.set(of: node, walking: &at).map { Set(sets[Int32($0)]) } }
        return out
    }

    func testANodeTakesTheTilesOfEveryWayThroughIt() {
        // 1 way goes without lanes, 2 leave most of them idle, 1000 fill them.
        for ways in [1, 2, 60, 1000] as [Int64] {
            var expected: [Int64: Set<UInt16>] = [5000: [4]]
            for way in 0..<ways {
                for node in way * 3...way * 3 + 3 {
                    expected[node, default: []].formUnion(([[0, 1], [1, 2], [4]] as [Set<UInt16>])[Int(way % 3)])
                }
            }
            XCTAssertEqual(spread(ways: ways), expected, "\(ways) ways")
        }
    }

    func testNoWaysLeaveAnEmptyTableAndAFullBar() {
        var sets = TileSets(), extra = ExtraTilesBuilder()
        let told = Locked(0.0)
        let report = ProgressReport { at in told.withLock { $0 = at } }
        XCTAssertTrue(NodeSpread.spread([:], refs: [:], adding: &extra, naming: &sets, report: report).isEmpty)
        XCTAssertEqual(told.withLock { $0 }, 1)
    }
}

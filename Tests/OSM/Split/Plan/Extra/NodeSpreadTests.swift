import XCTest

@testable import kmap

final class NodeSpreadTests: XCTestCase {
    private func spread(
        _ wayTiles: [Int64: Int32],
        refs: [Int64: [Int64]],
        members: [NodeClaim] = [],
        sets: TileSets,
        asking nodes: [Int64]
    ) -> [Int64: [UInt16]] {
        var sets = sets
        let built = NodeSpread.spread(wayTiles, refs: refs, members: members, naming: &sets)
        let cursor = built.cursor()
        var out: [Int64: [UInt16]] = [:]
        for node in nodes { out[node] = cursor.index(of: node).map { sets[Int32(built.set(at: $0))] } }
        return out
    }

    func testANodeTakesTheTilesOfEveryWayThroughIt() {
        // Ways of 4 nodes, 1 of them shared with the next way. Fewer than the workers, and more.
        let tiles: [Set<UInt16>] = [[0, 1], [1, 2], [4]]
        for ways in [1, 2, 60, 5000] as [Int64] {
            var sets = TileSets()
            let names = tiles.map { sets.intern($0) }
            var wayTiles: [Int64: Int32] = [:], refs: [Int64: [Int64]] = [:]
            var expected: [Int64: Set<UInt16>] = [50_000: [4]]
            for way in 0..<ways {
                wayTiles[way] = names[Int(way % 3)]
                refs[way] = (0..<4).map { way * 3 + $0 }
                for node in refs[way]! { expected[node, default: []].formUnion(tiles[Int(way % 3)]) }
            }
            // Its nodes are in no file.
            wayTiles[-1] = names[0]
            let members = [NodeClaim(nodes: [50_000], set: names[2])]
            let found = spread(wayTiles, refs: refs, members: members, sets: sets, asking: Array(0...50_001))
            XCTAssertEqual(found, expected.mapValues { $0.sorted() }, "\(ways) ways")
        }
    }

    func testANodeMetManyTimesJoinsItsSets() {
        var sets = TileSets()
        let first = sets.intern([1, 2]), second = sets.intern([3]), third = sets.intern([2, 9])
        let members = [
            NodeClaim(nodes: [100], set: third), NodeClaim(nodes: [100, 200, 100], set: second),
            NodeClaim(nodes: [100, 100], set: first), NodeClaim(nodes: [], set: first)
        ]
        XCTAssertEqual(
            spread([:], refs: [:], members: members, sets: sets, asking: [99, 100, 101, 200]),
            [100: [1, 2, 3, 9], 200: [3]]
        )
    }

    func testNodesInNoOrderAndFarApartAreAllFound() {
        var random = SplitMix64(state: 14)
        var sets = TileSets()
        let names = (0..<5).map { sets.intern([UInt16($0)]) }
        var wayTiles: [Int64: Int32] = [:], refs: [Int64: [Int64]] = [:]
        var expected: [Int64: Set<UInt16>] = [:]
        for way in Int64(0)..<400 {
            // Most in 1 narrow stretch, the others anywhere, the ends of the numbers included.
            let nodes = (0..<Int.random(in: 0...60, using: &random)).map { _ -> Int64 in
                switch Int.random(in: 0..<20, using: &random) {
                case 0: Int64.random(in: .min ... .max, using: &random)
                case 1: [.min, .max].randomElement(using: &random)!
                default: Int64.random(in: 1000...3000, using: &random)
                }
            }
            let tile = Int.random(in: 0..<5, using: &random)
            wayTiles[way] = names[tile]
            refs[way] = nodes
            for node in nodes { expected[node, default: []].insert(UInt16(tile)) }
        }
        let asked = (expected.keys + [0, 999, 3001]).sorted()
        XCTAssertEqual(spread(wayTiles, refs: refs, sets: sets, asking: asked), expected.mapValues { $0.sorted() })
    }

    func testNoWaysLeaveAnEmptyTableAndAFullBar() {
        var sets = TileSets()
        let told = Locked(0.0)
        let report = ProgressReport { at in told.withLock { $0 = at } }
        XCTAssertTrue(NodeSpread.spread([:], refs: [:], members: [], naming: &sets, report: report).isEmpty)
        XCTAssertEqual(told.withLock { $0 }, 1)
    }
}

import XCTest

@testable import kmap

final class NodeWritePassTests: XCTestCase {
    /// Node 1 in tile 0, 2 on the border of 0 and 1, 3 beyond the map and 4 in tile 1, both
    /// planned for 1 and 2, and 5 in no table.
    private let expected: [Int: [Int64]] = [0: [1, 2], 1: [2, 3, 4], 2: [3, 4]]

    private func pass(tellsRepeats: Bool) -> NodeWritePass {
        let nodes = NodeAreas(expecting: 4)
        var both = AreaHits()
        both.add(0)
        both.add(1)
        nodes.table.append(ids: [1, 2, 3, 4], values: [0, nodes.names.name(both), AreaNames.outside, 1])
        nodes.table.endFile()
        nodes.table.seal()
        var sets = TileSets()
        let further = sets.intern([1, 2])
        let plan = SplitPlan(nodeTiles: ExtraTiles(ids: IDIndex([3, 4]), sets: [further, further]), sets: sets.packed())
        let repeats = tellsRepeats ? NodeRepeats(nodes.table, file: 0) : nil
        var pass = NodeWritePass(nodes: nodes, plan: plan, tiles: 3, repeats: repeats)
        pass.begin(OSMBlock())
        for id in Int64(1)...5 { pass.node(id: id, lat: 1, lon: 2, tags: [], block: OSMBlock()) }
        return pass
    }

    func testANodeGoesToItsTilesAndThePlansByBucket() {
        let pass = pass(tellsRepeats: true)
        var found: [Int: [Int64]] = [:]
        pass.buckets.forEachRun { found[$0] = $1.rows.map(\.id) }
        XCTAssertEqual(found, expected)
        XCTAssertTrue(pass.singles.isEmpty)
    }

    func testANodeGoesToTheSameTilesOneByOneWhereTheRepeatsAreNotTold() {
        let pass = pass(tellsRepeats: false)
        var found: [Int: [Int64]] = [:]
        for (node, target) in pass.singles {
            switch target {
            case .one(let tile): found[Int(tile), default: []].append(node.id)
            case .span(let span): for tile in pass.spans[Int(span)] { found[Int(tile), default: []].append(node.id) }
            }
        }
        XCTAssertEqual(found, expected)
    }
}

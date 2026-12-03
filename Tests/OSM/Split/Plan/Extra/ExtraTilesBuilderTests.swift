import XCTest

@testable import kmap

final class ExtraTilesBuilderTests: XCTestCase {
    private func stretch(_ nodes: [Int64], _ set: Int32) -> [NodeSet] { nodes.map { NodeSet(node: $0, set: set) } }

    private func tiles(_ builder: ExtraTilesBuilder, sets: TileSets, upTo last: Int64) -> [Int64: [UInt16]] {
        var builder = builder, sets = sets
        let extra = builder.build(naming: &sets)
        var at = 0, out: [Int64: [UInt16]] = [:]
        for node in 0...last { out[node] = extra.set(of: node, walking: &at).map { sets[Int32($0)] } }
        return out
    }

    func testEveryNodeIsFoundHoweverItWasAdded() {
        var sets = TileSets(), builder = ExtraTilesBuilder()
        let single = sets.intern([7]), many = [sets.intern([1]), sets.intern([2]), sets.intern([3])]
        for node in [Int64(50), 10, 90, 30] { builder.add(node, set: single) }
        // Overlapping ranges, and an odd number of them.
        builder.add(sorted: stretch([20, 40, 60], many[0]))
        builder.add(sorted: stretch([15, 35, 95], many[1]))
        builder.add(sorted: [])
        builder.add(sorted: stretch([5, 80], many[2]))
        let found = tiles(builder, sets: sets, upTo: 100)
        XCTAssertEqual(found.keys.sorted(), [5, 10, 15, 20, 30, 35, 40, 50, 60, 80, 90, 95])
        XCTAssertEqual(found[30], [7])
        XCTAssertEqual(found[95], [2])
    }

    func testANodeMetMoreThanOnceJoinsItsSets() {
        var sets = TileSets(), builder = ExtraTilesBuilder()
        let first = sets.intern([1, 2]), second = sets.intern([3]), third = sets.intern([2, 9])
        builder.add(sorted: stretch([100], first))
        builder.add(sorted: stretch([100, 200], second))
        builder.add(sorted: stretch([100, 100], third))
        XCTAssertEqual(tiles(builder, sets: sets, upTo: 200), [100: [1, 2, 3, 9], 200: [3]])
    }

    func testNothingAddedBuildsNothing() {
        var sets = TileSets(), builder = ExtraTilesBuilder()
        XCTAssertTrue(builder.build(naming: &sets).isEmpty)
    }
}

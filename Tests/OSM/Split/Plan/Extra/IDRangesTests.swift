import XCTest

@testable import kmap

final class IDRangesTests: XCTestCase {
    private func ranges(_ count: Int, over nodes: [Int64]) -> IDRanges {
        // In claims of 7, in 2 parts.
        let claims = stride(from: 0, to: nodes.count, by: 7).map {
            NodeClaim(nodes: Array(nodes[$0..<min($0 + 7, nodes.count)]), set: 0)
        }
        let half = claims.count / 2
        return IDRanges(count, over: [Array(claims[..<half]), Array(claims[half...])], nodes: nodes.count)
    }

    func testTheRangesFollowTheNodesAndNotTheNumbers() {
        // 9 nodes of 10 are in 1/1000 of the numbers.
        var random = SplitMix64(state: 15)
        let nodes = (0..<50_000).map { _ in
            Int.random(in: 0..<10, using: &random) == 0
                ? Int64.random(in: 0...100_000_000, using: &random)
                : Int64.random(in: 500_000...600_000, using: &random)
        }
        let ranges = ranges(16, over: nodes)
        XCTAssertEqual(ranges.count, 16)
        var held = [Int](repeating: 0, count: 16)
        for node in nodes { held[ranges.range(of: node, near: 0)] += 1 }
        for (range, count) in held.enumerated() {
            XCTAssertGreaterThan(count, 50_000 / 16 / 2, "range \(range)")
            XCTAssertLessThan(count, 50_000 / 16 * 2, "range \(range)")
        }
    }

    func testALongClaimCountsAsMuchAsManyShortOnes() {
        let short = (Int64(0)..<20_000).map { NodeClaim(nodes: [$0], set: 0) }
        let long = NodeClaim(nodes: Array(20_000..<40_000), set: 0)
        let ranges = IDRanges(4, over: [short, [long]], nodes: 40_000)
        var held = [Int](repeating: 0, count: 4)
        for node in Int64(0)..<40_000 { held[ranges.range(of: node, near: 0)] += 1 }
        for (range, count) in held.enumerated() { XCTAssertEqual(count, 10_000, accuracy: 1000, "range \(range)") }
    }

    func testARangeIsTheSameWhereverTheSearchStarts() {
        let ranges = ranges(5, over: (0..<1000).map { $0 * 3 })
        var last = 0
        for id in Int64(-5)...3005 {
            let found = ranges.range(of: id, near: 0)
            XCTAssertGreaterThanOrEqual(found, last, "the ranges ascend")
            for near in 0..<5 { XCTAssertEqual(ranges.range(of: id, near: near), found, "id \(id) from \(near)") }
            last = found
        }
        XCTAssertEqual(last, 4)
    }

    func testFewNodesOrNoneStillHaveARange() {
        XCTAssertEqual(ranges(8, over: []).count, 1)
        XCTAssertEqual(ranges(8, over: []).range(of: 5, near: 0), 0)
        let one = ranges(8, over: [42])
        for id in [Int64.min, 41, 42, 43, .max] {
            XCTAssertTrue((0..<one.count).contains(one.range(of: id, near: 0)))
        }
        XCTAssertEqual(one.range(of: 42, near: 0), one.range(of: 42, near: 7))
    }
}

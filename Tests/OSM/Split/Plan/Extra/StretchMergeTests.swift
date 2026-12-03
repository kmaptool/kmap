import XCTest

@testable import kmap

final class StretchMergeTests: XCTestCase {
    func testAnyNumberOfStretchesComesOutSortedWithTiesInOrder() {
        var random = SplitMix64(state: 9)
        for count in 0..<12 {
            var pairs: [NodeSet] = [], stretches: [Range<Int>] = []
            for stretch in 0..<count {
                let nodes = (0..<Int.random(in: 0...20, using: &random)).map { _ in
                    Int64.random(in: 0...30, using: &random)
                }
                stretches.append(pairs.count..<pairs.count + nodes.count)
                pairs += nodes.sorted().map { NodeSet(node: $0, set: Int32(stretch)) }
            }
            let expected = pairs.enumerated().sorted { ($0.element.node, $0.offset) < ($1.element.node, $1.offset) }
            StretchMerge.merge(&pairs, stretches: stretches)
            XCTAssertEqual(pairs.map(\.node), expected.map(\.element.node), "\(count) stretches")
            XCTAssertEqual(pairs.map(\.set), expected.map(\.element.set), "\(count) stretches")
        }
    }
}

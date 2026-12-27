import XCTest

@testable import kmap

final class SearchHeapTests: XCTestCase {
    func testTheNearestComesFirst() {
        var numbers = SplitMix64(state: 7)
        let distances = (0..<500).map { _ in Double(Int.random(in: 0..<200, using: &numbers)) }
        var heap = SearchHeap()
        for (node, distance) in distances.enumerated() { heap.push(distance, Int32(node)) }
        var popped: [Double] = []
        while let (distance, node) = heap.pop() {
            XCTAssertEqual(distance, distances[Int(node)])
            popped.append(distance)
        }
        XCTAssertEqual(popped, distances.sorted())
    }
}

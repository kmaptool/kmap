import XCTest

@testable import kmap

final class IDMergeTests: XCTestCase {
    func testTheCutTakesWhatAOnePieceMergeWould() {
        var random = SplitMix64(state: 7)
        for _ in 0..<200 {
            func next(_ below: UInt64) -> Int64 {
                Int64(random.next() % below)
            }
            let left = (0..<Int(next(20))).map { _ in next(10) }.sorted()
            let right = (0..<Int(next(20))).map { _ in next(10) }.sorted()
            var both = left + right
            both.withUnsafeMutableBufferPointer { from in
                var l = 0, r = 0
                for count in 0...(left.count + right.count) {
                    let cut = IDMerge.split(from, low: 0, middle: left.count, high: left.count + right.count, at: count)
                    XCTAssertEqual(cut, l, "\(left) \(right) at \(count)")
                    if l < left.count && (r == right.count || left[l] <= right[r]) { l += 1 } else { r += 1 }
                }
            }
        }
    }

    func testARoundMergesPairsAndALoneRun() {
        // 2 whole pairs, and a last run without a partner.
        var ids = [1, 4, 4, 2, 4, 9, 0, 5, 7, 0, 6, 8, 3, 5].map(Int64.init)
        for lanes in [1, 2, 7, 40] {
            var out = [Int64](repeating: -1, count: ids.count)
            ids.withUnsafeMutableBufferPointer { from in
                out.withUnsafeMutableBufferPointer { IDMerge.round(from: from, into: $0, runs: 3, lanes: lanes) }
            }
            XCTAssertEqual(out, [1, 2, 4, 4, 4, 9, 0, 0, 5, 6, 7, 8, 3, 5], "\(lanes) lanes")
        }
    }
}

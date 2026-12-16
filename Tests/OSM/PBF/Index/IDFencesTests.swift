import CVector
import XCTest

@testable import kmap

final class IDFencesTests: XCTestCase {
    func testTheWindowHoldsTheIDWhereverItIs() {
        let ids = (0..<1000).map { Int64($0 * 3 + 10) }
        let fences = IDFences(over: ids, stride: 64)
        for (at, id) in ids.enumerated() {
            XCTAssertTrue(fences.window(of: id, among: ids.count)?.contains(at) == true, "id \(id)")
        }
        XCTAssertNil(fences.window(of: 9, among: ids.count), "below the first")
        XCTAssertEqual(fences.window(of: .max, among: ids.count)?.upperBound, 1000)
    }

    func testNoIDsHaveNoFences() {
        XCTAssertTrue(IDFences.none.isEmpty)
        XCTAssertNil(IDFences.none.window(of: 1, among: 0))
    }

    func testAFencedSearchWithNothingToSearchFindsNothing() {
        let keys: [Int64] = [1, 2, 3, 4]
        let fences: [Int64] = [1, 3]
        let ids: [Int64] = [1, 3, 5]
        for (stride, keyCount, fenceCount) in [(0, 4, 2), (2, 0, 2), (2, 4, 0)] {
            var out = [Int64](repeating: 7, count: ids.count)
            kmap_find_fenced(keys, keyCount, fences, fenceCount, stride, ids, ids.count, &out)
            XCTAssertEqual(out, [-1, -1, -1], "stride \(stride), \(keyCount) keys, \(fenceCount) fences")
        }
        var found = [Int64](repeating: 7, count: ids.count)
        kmap_find_fenced(keys, keys.count, fences, fences.count, 2, ids, ids.count, &found)
        XCTAssertEqual(found, [0, 2, -1])
    }

    private func checkFenced(keys: [Int64], ids: [Int64], stride: Int = 8, _ note: String) {
        let fences = Swift.stride(from: 0, to: keys.count, by: stride).map { keys[$0] }
        var out = [Int64](repeating: 99, count: ids.count)
        keys.withUnsafeBufferPointer { k in
            fences.withUnsafeBufferPointer { f in
                ids.withUnsafeBufferPointer { i in
                    out.withUnsafeMutableBufferPointer { o in
                        kmap_find_fenced(
                            k.baseAddress,
                            k.count,
                            f.baseAddress,
                            f.count,
                            stride,
                            i.baseAddress,
                            i.count,
                            o.baseAddress
                        )
                    }
                }
            }
        }
        for (at, id) in ids.enumerated() {
            let expected = keys.firstIndex(of: id).map { Int64($0) } ?? -1
            XCTAssertEqual(out[at], expected, "\(note): id \(id)")
        }
    }

    func testRowsOfIDsAreFoundWhereverTheTableHasGaps() {
        // Hits after misses, misses after hits, and rows longer than a batch of 16.
        var keys: [Int64] = []
        for id in 0..<2000 where id % 7 != 3 && (id / 50) % 3 != 1 { keys.append(Int64(id)) }
        let longRow: [Int64] = (0..<2000).map { Int64($0) }
        let noRows: [Int64] = (0..<2000).map { Int64(($0 * 37) % 2000) }
        var shortRows: [Int64] = []
        for start in 0..<300 { shortRows += [Int64(start * 6), Int64(start * 6 + 1), Int64(start * 6 + 2)] }
        checkFenced(keys: keys, ids: longRow, "1 long row")
        checkFenced(keys: keys, ids: noRows, "no rows")
        checkFenced(keys: keys, ids: shortRows, "short rows")
    }

    func testTheTopIDIsNotFollowedByTheBottomOne() {
        // INT64_MAX + 1 wraps to INT64_MIN.
        let keys: [Int64] = [Int64.min, -1, 0, 5, Int64.max]
        checkFenced(keys: keys, ids: [Int64.max, Int64.min], stride: 2, "the wrap")
        checkFenced(keys: keys, ids: [Int64.max - 1, Int64.max, Int64.min, Int64.min + 1], stride: 2, "around it")
    }
}

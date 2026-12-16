import XCTest

@testable import kmap

final class IDOverlapTests: XCTestCase {
    /// Against a set, with the 2 runs given either way round.
    private func check(_ left: [Int64], _ right: [Int64], _ note: String) {
        let packs = [left, right].map { ids in
            let packed = PackedIDs(expecting: ids.count)
            ids.withUnsafeBufferPointer { packed.append($0) }
            return packed
        }
        let first = IDRun(start: 100, ids: packs[0].close())
        let second = IDRun(start: 100 + left.count, ids: packs[1].close())
        let shared = left.filter(Set(right).contains)
        for isTurned in [false, true] {
            let (one, other) = isTurned ? (second, first) : (first, second)
            let (ids, others) = isTurned ? (right, left) : (left, right)
            let found = IDOverlap.of(one, other) { _, _ in true }
            XCTAssertEqual(found.map(\.id), shared, "\(note), turned: \(isTurned)")
            for pair in found {
                XCTAssertEqual(ids[pair.first - one.start], pair.id, note)
                XCTAssertEqual(others[pair.second - other.start], pair.id, note)
            }
            let some = IDOverlap.of(one, other) { at, _ in ids[at - one.start] % 3 == 0 }
            XCTAssertEqual(some.map(\.id), shared.filter { $0 % 3 == 0 }, "\(note), some, turned: \(isTurned)")
        }
        withExtendedLifetime(packs) {}
    }

    func testTheIDsOfBothAreFoundWithTheirPlacesInEither() {
        var random = SplitMix64(state: 23)
        for (left, right) in [(0, 0), (0, 50), (1, 1), (300, 20_000), (30_000, 30_000)] {
            let ids = [left, right].map { count in
                Set((0..<count).map { _ in Int64.random(in: 0...60_000, using: &random) }).sorted()
            }
            check(ids[0], ids[1], "\(left) and \(right)")
        }
    }

    func testRunsThatMeetInPartOrNotAtAll() {
        let long = (Int64(0)..<20_000).map { $0 * 2 }
        // The shorter run begins and ends before, within and after the longer one.
        for start in [-40_000, -20_000, -19_999, -10_000, 0, 10_000, 39_000, 39_998, 39_999, 50_000] as [Int64] {
            check(long, (0..<10_001).map { start + $0 * 2 }, "from \(start)")
            check(long, (0..<10_000).map { start + $0 }, "in a row from \(start)")
        }
        check([.min, 0, .max], [.min, .max], "the ends of the numbers")
        check([.min], [.max], "1 at either end")
    }
}

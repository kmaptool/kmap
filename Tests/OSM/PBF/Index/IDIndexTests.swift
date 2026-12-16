import CVector
import XCTest

@testable import kmap

/// Against a dictionary, on every tier of vector code.
final class IDIndexTests: XCTestCase {
    private func check(_ ids: [Int64], asking asked: [Int64], _ note: String) {
        let index = IDIndex(ids)
        XCTAssertEqual(index.count, ids.count)
        let places = Dictionary(uniqueKeysWithValues: ids.enumerated().map { ($1, $0) })
        let expected = asked.map { places[$0] }
        VectorTiers.each { tier in
            var found = [Int64](repeating: -7, count: asked.count)
            asked.withUnsafeBufferPointer { asked in
                found.withUnsafeMutableBufferPointer { index.indices(of: asked, into: $0.baseAddress!) }
            }
            XCTAssertEqual(found.map { $0 < 0 ? nil : Int($0) }, expected, "\(note), all at once, tier \(tier)")
            XCTAssertEqual(asked.map(index.index(of:)), expected, "\(note), 1 by 1, tier \(tier)")
        }
    }

    /// Ids whose steps make blocks of 1, 2, 4 and 8 bytes an id.
    private func ids(_ count: Int, steps: [ClosedRange<Int64>], _ random: inout SplitMix64) -> [Int64] {
        var ids: [Int64] = [], id: Int64 = -1000
        while ids.count < count {
            let step = steps[ids.count / 100 % steps.count]
            id += Int64.random(in: step, using: &random)
            ids.append(id)
        }
        return ids
    }

    func testIDsOfEveryWidthAreFoundAndNoOthers() {
        var random = SplitMix64(state: 21)
        let widths: [(String, [ClosedRange<Int64>])] = [
            ("in a row", [1...1]), ("1 byte", [1...3]), ("2 bytes", [1...900]), ("4 bytes", [1000...40_000_000]),
            ("8 bytes", [1_000_000_000...90_000_000_000_000]), ("mixed", [1...1, 1...500, 1...9_000_000, 1...(1 << 40)])
        ]
        for (name, steps) in widths {
            for count in [1, 2, 63, 64, 65, 127, 128, 129, 4095, 4096, 4097, 9000] {
                let ids = ids(count, steps: steps, &random)
                var asked = ids.filter { _ in Int.random(in: 0..<3, using: &random) > 0 }
                for id in ids.prefix(300) { asked += [id - 1, id + 1] }
                for id in ids.suffix(100) { asked += [id + 255, id + 256, id + 65_535, id + 65_536, id + (1 << 32)] }
                asked += [Int64.min, Int64.min + 1, -1, 0, 1, Int64.max - 1, Int64.max]
                check(ids, asking: asked, "\(name), \(count) ids in order")
                check(ids, asking: asked.shuffled(using: &random), "\(name), \(count) ids in no order")
            }
        }
    }

    func testTheEndsOfTheNumbersAreHeld() {
        let ids: [Int64] = [Int64.min, Int64.min + 1, -1, 0, 5, Int64.max - 1, Int64.max]
        // INT64_MAX + 1 wraps to INT64_MIN.
        let low = Int64.min, high = Int64.max
        check(ids, asking: [high, low, high - 1, high, low, low + 1, low + 2, 4, 5, 6], "the ends")
        check([.max], asking: [.max, .min, 0], "the last number")
        check([.min], asking: [.max, .min, 0], "the first number")
    }

    func testRowsOfIDsAreFoundWhereverThereAreGaps() {
        // Hits after misses, misses after hits, and rows longer than a batch of searches.
        let ids = (Int64(0)..<20_000).filter { $0 % 7 != 3 && ($0 / 50) % 3 != 1 }
        check(ids, asking: Array(0..<20_100), "1 long row")
        check(ids, asking: (Int64(0)..<20_000).map { ($0 * 37) % 20_000 }, "no rows")
        let starts = (Int64(0)..<3000).map { $0 * 6 }
        check(ids, asking: starts.flatMap { Array($0...$0 + 2) }, "short rows")
        for count in 0..<40 { check(ids, asking: Array(0..<Int64(count)), "a row of \(count)") }
        check(Array(0..<5000), asking: Array(-200..<5200), "a row past both ends of a whole one")
        check((0..<5000).filter { $0 != 2500 }, asking: Array(1000..<4000), "a row over 1 gap")
    }

    func testNoIDsHoldNothing() {
        check([], asking: [.min, 0, 1, .max], "none")
    }

    func testIDsTakeAsManyBytesAsTheirBlockNeeds() {
        let packed = PackedIDs(expecting: 0)
        for (step, start) in [(1, 0), (100, 1 << 20), (1 << 20, 1 << 40), (1 << 50, 1 << 41)] as [(Int64, Int64)] {
            for at in 0..<Int64(64) { packed.append(start + at * step) }
        }
        let ids = packed.close()
        XCTAssertEqual((0..<4).map { ids.spots[$0] & 3 }, [0, 1, 2, 3])
        XCTAssertEqual((0..<4).map { ids.spots[$0] >> 2 }, [0, 1, 3, 7], "end to end, in units of 64 bytes")
        withExtendedLifetime(packed) {}
    }
}

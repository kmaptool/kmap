import XCTest

@testable import kmap

final class IDCursorTests: XCTestCase {
    /// Runs over the same numbers.
    private func runs(
        _ lengths: [Int],
        _ random: inout SplitMix64
    ) -> (packs: [PackedIDs], runs: [IDRun], ids: [[Int64]]) {
        var packs: [PackedIDs] = [], runs: [IDRun] = [], all: [[Int64]] = []
        var start = 100
        for length in lengths {
            let packed = PackedIDs(expecting: length)
            var ids: [Int64] = [], id: Int64 = -200
            for _ in 0..<length {
                // Rows, small steps and long ones.
                id += [1, 1, Int64.random(in: 1...9, using: &random), Int64.random(in: 1...5000, using: &random)]
                    .randomElement(using: &random)!
                ids.append(id)
                packed.append(id)
            }
            packs.append(packed)
            runs.append(IDRun(start: start, ids: packed.close()))
            all.append(ids)
            start += length
        }
        return (packs, runs, all)
    }

    private func check(_ cursor: IDCursor, _ runs: [IDRun], _ ids: [[Int64]], asking asked: [Int64], _ note: String) {
        let places = zip(runs, ids).map { run, ids in
            Dictionary(uniqueKeysWithValues: ids.enumerated().map { ($1, run.start + $0) })
        }
        for id in asked {
            let expected = places.compactMap { $0[id] }
            if let found = cursor.index(of: id) {
                XCTAssertTrue(expected.contains(found), "id \(id) at \(found), \(note)")
            } else {
                XCTAssertTrue(expected.isEmpty, "id \(id) not found, \(note)")
            }
        }
    }

    func testEveryOrderOfAskingFindsTheSame() {
        var random = SplitMix64(state: 24)
        for lengths in [[0], [1], [64], [65], [3000], [0, 500], [500, 0, 700], [2000, 10, 1500]] {
            let (packs, runs, ids) = runs(lengths, &random)
            let cursor = IDCursor(over: runs, of: packs as AnyObject)
            let held = ids.joined().sorted()
            let near = held.flatMap { [$0 - 1, $0, $0, $0 + 1] }
            check(cursor, runs, ids, asking: held, "\(lengths), in order")
            check(cursor, runs, ids, asking: held.reversed(), "\(lengths), backwards")
            check(cursor, runs, ids, asking: near, "\(lengths), with ids between")
            check(cursor, runs, ids, asking: near.shuffled(using: &random), "\(lengths), in no order")
            check(cursor, runs, ids, asking: [.min, .max, .min, 0, .max, .max, .min], "\(lengths), the ends")
        }
    }

    func testTheEndsOfTheNumbersAreFound() {
        let index = IDIndex([.min, 0, .max])
        let cursor = index.cursor()
        for _ in 0..<2 {
            XCTAssertEqual([.min, 0, .max].map(cursor.index(of:)), [0, 1, 2])
            XCTAssertEqual([Int64.max, .min, 1, 0].map(cursor.index(of:)), [2, 0, nil, 1])
        }
    }

    func testNoRunsHoldNothing() {
        XCTAssertNil(IDCursor(over: [], of: self).index(of: 1))
        XCTAssertNil(IDIndex([]).cursor().index(of: 1))
    }
}

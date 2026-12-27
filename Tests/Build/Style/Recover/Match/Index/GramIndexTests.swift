import XCTest

@testable import kmap

final class GramIndexTests: XCTestCase {
    private func votes(_ index: GramIndex, _ grams: [UInt64]) -> [Int32: Int] {
        var votes: [Int32: Int] = [:]
        index.vote(grams, into: &votes)
        return votes
    }

    func testEachWayIsCountedForEachOfItsGrams() {
        let high = UInt64.max - 1
        let index = GramIndex([(gram: high, slot: 2), (gram: 5, slot: 1), (gram: 5, slot: 2), (gram: 6, slot: 1)])
        XCTAssertEqual(votes(index, [5, 6, high]), [1: 2, 2: 2])
        XCTAssertEqual(votes(index, [7, 4, .max, 0]), [:], "beside those there are")
        XCTAssertEqual(votes(index, [5, 5]), [1: 2, 2: 2])
        XCTAssertEqual(votes(GramIndex(), [0, 5, .max]), [:])
    }

    func testAllGramsAreFoundWhateverTheirBits() {
        var pairs: [(gram: UInt64, slot: Int32)] = []
        for slot in 0..<500 { pairs.append((gram: UInt64(slot) &* 0x9E37_79B9_7F4A_7C15, slot: Int32(slot))) }
        let index = GramIndex(pairs.reversed())
        for pair in pairs { XCTAssertEqual(votes(index, [pair.gram]), [pair.slot: 1]) }
    }

    func testAGramOfManyWaysTellsNothing() {
        for (count, isCounted) in [(GramIndex.tooCommon, true), (GramIndex.tooCommon + 1, false)] {
            let index = GramIndex((0..<count).map { (gram: 9, slot: Int32($0)) })
            XCTAssertEqual(votes(index, [9]).count, isCounted ? count : 0)
        }
    }
}

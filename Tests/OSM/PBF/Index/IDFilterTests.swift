import XCTest

@testable import kmap

final class IDFilterTests: XCTestCase {
    func testEveryIDPutInIsFound() {
        let ids: [Int64] = (0..<5000).map { Int64($0) * 7919 + 1_000_000_000 }
        let filter = IDFilter(ids)
        for id in ids { XCTAssertTrue(filter.mayContain(id), "\(id) was put in and denied") }
    }

    func testConsecutiveIDsAreFound() {
        // The ids come in long runs, whose low bits alone would fill a few words.
        let ids: [Int64] = Array(9_000_000_000..<9_000_010_000)
        let filter = IDFilter(ids)
        for id in ids { XCTAssertTrue(filter.mayContain(id)) }
    }

    func testAFilterOfNothingHasNothing() {
        XCTAssertFalse(IDFilter([]).mayContain(0))
        XCTAssertFalse(IDFilter([]).mayContain(1))
    }

    func testNegativeAndExtremeIDsAreFound() {
        let ids: [Int64] = [-1, -2, -999_999, 0, 1, .max, .min, .max - 1]
        let filter = IDFilter(ids)
        for id in ids { XCTAssertTrue(filter.mayContain(id), "\(id)") }
    }

    func testASingleIDDoesNotMatchEverything() {
        let filter = IDFilter([42])
        XCTAssertTrue(filter.mayContain(42))
        var wrong = 0
        for id in Int64(0)..<10_000 where id != 42 && filter.mayContain(id) { wrong += 1 }
        // A wrong yes is possible, many are not.
        XCTAssertLessThan(wrong, 200)
    }

    func testTheFalseYesRateIsSmallEnoughToBeWorthIt() {
        // 1 in 72 at most, with some slack.
        let ids: [Int64] = (0..<20_000).map { Int64($0) * 104_729 }
        let filter = IDFilter(ids)
        let present = Set(ids)
        var yes = 0, asked = 0
        for candidate in (0..<200_000).map({ Int64($0) * 31 + 7 }) where !present.contains(candidate) {
            asked += 1
            if filter.mayContain(candidate) { yes += 1 }
        }
        XCTAssertGreaterThan(asked, 100_000)
        XCTAssertLessThan(
            Double(yes) / Double(asked),
            0.02,
            "\(yes) wrong of \(asked)"
        )
    }

    func testItGrowsWithTheSetRatherThanStayingFixed() {
        // Not a fixed size, which would be full for a continent.
        let many: [Int64] = (0..<100_000).map { Int64($0) * 15_485_863 }
        let filter = IDFilter(many)
        let present = Set(many)
        var yes = 0, asked = 0
        for candidate in (0..<100_000).map({ Int64($0) * 7 + 3 }) where !present.contains(candidate) {
            asked += 1
            if filter.mayContain(candidate) { yes += 1 }
        }
        XCTAssertLessThan(Double(yes) / Double(asked), 0.02)
    }
}

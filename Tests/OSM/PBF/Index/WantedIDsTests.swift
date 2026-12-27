import XCTest

@testable import kmap

final class WantedIDsTests: XCTestCase {
    func testTheWantedIDsAnswerAsAStepByStepWalkDoes() {
        // Close ids, far jumps, and starts over below.
        var seed: UInt64 = 0x2545_F491_4F6C_DD1D
        func next() -> UInt64 {
            seed ^= seed << 13; seed ^= seed >> 7; seed ^= seed << 17
            return seed
        }
        var wantedSet = Set<Int64>()
        while wantedSet.count < 5_000 { wantedSet.insert(Int64(next() % 200_000)) }
        let wanted = wantedSet.sorted()
        var fast = WantedIDs(sorted: wanted)
        var at = 0, lastID = Int64.min
        for _ in 0..<40 {
            var id = Int64(next() % 200_000)
            for _ in 0..<500 {
                // A plain walk.
                if id < lastID { at = 0 }
                lastID = id
                while at < wanted.count, wanted[at] < id { at += 1 }
                let expected = at < wanted.count && wanted[at] == id ? at : nil
                XCTAssertEqual(fast.rank(of: id), expected, "id \(id)")
                id += next() % 7 == 0 ? Int64(next() % 20_000) : Int64(next() % 40)
            }
        }
    }

    func testTheWantedIDsSayWhereAnIDStands() {
        var wanted = WantedIDs(sorted: [3, 8, 20, 21])
        XCTAssertNil(wanted.rank(of: 1))
        XCTAssertEqual(wanted.rank(of: 3), 0)
        XCTAssertNil(wanted.rank(of: 4))
        XCTAssertEqual(wanted.rank(of: 20), 2)
        XCTAssertEqual(wanted.rank(of: 21), 3)
        XCTAssertNil(wanted.rank(of: 99))
        // A worker starting over.
        XCTAssertEqual(wanted.rank(of: 8), 1)
        XCTAssertTrue(wanted.contains(21))
    }
}

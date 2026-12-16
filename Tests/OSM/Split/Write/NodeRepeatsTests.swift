import XCTest

@testable import kmap

final class NodeRepeatsTests: XCTestCase {
    private func table(_ files: [[Int64]]) -> IDTable {
        let table = IDTable(expecting: 10)
        for ids in files {
            table.append(ids: ids, values: ids.map { _ in 0 })
            table.endFile()
        }
        table.seal()
        return table
    }

    func testOnlyWhatAnEarlierFileHeldIsARepeat() throws {
        let files: [[Int64]] = [[1, 2, 5], [2, 3], [1, 3, 9]]
        let table = table(files)
        let found = try files.enumerated().map { file, ids in
            let repeats = try XCTUnwrap(NodeRepeats(table, file: file))
            return ids.filter { repeats.isRepeat($0) }
        }
        XCTAssertEqual(found, [[], [2], [1, 3]])
    }

    func testAFileOutOfOrderLeavesTheRepeatsUntoldUnlessItIsTheOnlyOne() throws {
        let several = table([[5, 1, 2], [2, 3]])
        XCTAssertNil(NodeRepeats(several, file: 0))
        XCTAssertNil(NodeRepeats(several, file: 1))
        let only = try XCTUnwrap(NodeRepeats(table([[5, 1, 5]]), file: 0))
        XCTAssertFalse(only.isRepeat(5), "1 file is written as it is")
    }
}

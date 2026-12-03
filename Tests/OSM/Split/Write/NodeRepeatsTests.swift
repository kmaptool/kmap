import XCTest

@testable import kmap

final class NodeRepeatsTests: XCTestCase {
    private func repeats(_ files: [[Int64]]) -> [[Int64]] {
        let table = IDTable(expecting: 10)
        for ids in files {
            table.append(ids: ids, values: ids.map { _ in 0 })
            table.endFile()
        }
        table.seal()
        var repeats = NodeRepeats(table, inputs: files.count)
        return files.enumerated().map { file, ids in
            repeats.start(file: file)
            return ids.filter { repeats.isRepeat($0) }
        }
    }

    func testOnlyWhatAnEarlierFileHeldIsARepeat() {
        XCTAssertEqual(repeats([[1, 2, 5], [2, 3], [1, 3, 9]]), [[], [2], [1, 3]])
        XCTAssertEqual(repeats([[5, 1, 2], [2, 3], [1, 3, 9]]), [[], [2], [1, 3]], "with a file out of order")
    }
}

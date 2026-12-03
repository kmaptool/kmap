import XCTest

@testable import kmap

final class IDFileCursorTests: XCTestCase {
    private func table(files: [[Int64]]) -> IDTable {
        let nodes = IDTable(expecting: files.reduce(0) { $0 + $1.count })
        for ids in files {
            nodes.append(ids: ids, values: ids.map { _ in 0 })
            nodes.endFile()
        }
        return nodes
    }

    func testACursorFindsExactlyTheEarlierFilesNodes() {
        let nodes = table(files: [[10, 20, 30, 40], [15, 20, 35, 40, 50]])
        var earlier = (0..<1).map { IDFileCursor(nodes, file: $0) }
        XCTAssertEqual(earlier.count, 1)

        XCTAssertFalse(earlier[0].contains(15))
        XCTAssertTrue(earlier[0].contains(20), "20 is in the first file")
        XCTAssertFalse(earlier[0].contains(35))
        XCTAssertTrue(earlier[0].contains(40))
        XCTAssertFalse(earlier[0].contains(50), "past the stretch, and must stay out")
    }

    func testTheThirdFileSeesBothEarlierOnes() {
        let nodes = table(files: [[10, 20], [30, 40], [10, 25, 40, 60]])
        var earlier = (0..<2).map { IDFileCursor(nodes, file: $0) }
        XCTAssertEqual(earlier.count, 2)

        func repeated(_ id: Int64) -> Bool {
            var hit = false
            for i in earlier.indices where earlier[i].contains(id) { hit = true }
            return hit
        }
        XCTAssertTrue(repeated(10), "in the first file")
        XCTAssertFalse(repeated(25))
        XCTAssertTrue(repeated(40), "in the second file")
        XCTAssertFalse(repeated(60))
    }

    func testAnEmptyFileIsAnEmptyStretchAndNothingMore() {
        let nodes = table(files: [[10, 20], [], [15, 20]])
        XCTAssertTrue(nodes.filesAscend)
        XCTAssertEqual(nodes.fileEnds, [2, 2, 4])
        var earlier = (0..<2).map { IDFileCursor(nodes, file: $0) }
        XCTAssertEqual(earlier.count, 2)
        XCTAssertFalse(earlier[1].contains(15), "the empty stretch holds nothing")
        XCTAssertTrue(earlier[0].contains(20))
    }
}

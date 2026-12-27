import XCTest

@testable import kmap

final class GEDTMChunkUseTests: XCTestCase {
    func testAChunkGoesWithTheLastCellThatNeedsIt() throws {
        let folder = try scratchFolder()
        let files = Dictionary(uniqueKeysWithValues: (1...4).map { ($0, folder.appendingPathComponent("\($0)")) })
        for file in files.values { try FileTools.write("x", to: file) }
        let needs = [[1, 2], [2, 3], [3, 4]].map { GEDTMCellNeed(cell: cell(44, 10), tiles: $0) }
        let use = GEDTMChunkUse(needs, files: files)
        func left() -> [Int] { files.keys.sorted().filter { FileTools.exists(files[$0]!) } }
        use.converted(needs[0])
        XCTAssertEqual(left(), [2, 3, 4])
        use.converted(needs[1])
        XCTAssertEqual(left(), [3, 4], "of a cell that failed or was not reached")
    }
}

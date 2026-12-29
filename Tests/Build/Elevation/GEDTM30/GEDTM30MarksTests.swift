import XCTest

@testable import kmap

final class GEDTM30MarksTests: XCTestCase {
    func testAMarkIsOfItsCellAndEdition() throws {
        let folder = try scratchFolder(), marks = GEDTM30Marks(directory: folder, edition: "v1.2")
        XCTAssertFalse(marks.has(cell(86, 20)))
        try marks.leaveOutside(cell(86, 20))
        try marks.leaveSea(cell(44, 33))
        XCTAssertEqual(
            FolderListing.contents(of: folder).map(\.lastPathComponent).sorted(),
            ["N44E033.v1.2.sea", "N86E020.v1.2.out"]
        )
        XCTAssertTrue(marks.has(cell(86, 20)) && marks.has(cell(44, 33)))
        XCTAssertFalse(marks.has(cell(44, 34)))
        XCTAssertFalse(GEDTM30Marks(directory: folder, edition: "v1.3").has(cell(44, 33)))
    }

    func testAMarkReplacesTheOneWithoutAnEdition() throws {
        let folder = try scratchFolder()
        for name in ["N44E033.sea", "N44E034.sea"] {
            try FileTools.write(Data(), to: folder.appendingPathComponent(name))
        }
        try GEDTM30Marks(directory: folder, edition: "v1.2").leaveSea(cell(44, 33))
        XCTAssertEqual(
            FolderListing.contents(of: folder).map(\.lastPathComponent).sorted(),
            ["N44E033.v1.2.sea", "N44E034.sea"]
        )
    }
}

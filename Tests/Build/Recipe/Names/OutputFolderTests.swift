import XCTest

@testable import kmap

final class OutputFolderTests: RecipeTestCase {
    func testTheFolderSaysTheMapsOwnName() {
        var made = dated(recipe([region("small-region", "Small Region")]))
        XCTAssertEqual(made.outputFolder.name, "2026-08-21_small-region_borrowed_10m_dem")
        made.productName = "Lorem Ipsum Map"
        XCTAssertEqual(made.outputFolder.name, "2026-08-21_small-region_lorem-ipsum-map_borrowed_10m_dem")
    }

    func testABuildNeverWritesIntoAnEarlierOnesFolder() {
        // The files of the earlier build stay.
        let made = dated(recipe([region("small-region", "Small Region")]))
        let first = made.outputFolder.url
        XCTAssertEqual(made.outputFolder.free { _ in true }, first)
        XCTAssertTrue(OutputFolder.isName(first.lastPathComponent))
        for name in ["2026-10-05", "2026-10_crimea", "old 2026-10-05_crimea"] {
            XCTAssertFalse(OutputFolder.isName(name), name)
        }
        let second = made.outputFolder.free { $0 != first }
        XCTAssertEqual(second.lastPathComponent, made.outputFolder.name + "-2")
        let third = made.outputFolder.free { $0 != first && $0 != second }
        XCTAssertEqual(third.lastPathComponent, made.outputFolder.name + "-3")
        XCTAssertEqual(third.deletingLastPathComponent(), first.deletingLastPathComponent())
        // A gap is taken before the next number.
        XCTAssertEqual(made.outputFolder.free { $0 != first && $0 != third }, second)
    }
}

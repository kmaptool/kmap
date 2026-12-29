import XCTest

@testable import kmap

final class MapOptionsTests: MapOptionsTestCase {
    func testTheIndexReadsTheBoundariesWhereTheyAreInstalled() throws {
        XCTAssertEqual(index(context { $0.searchIndex = false }), [])
        XCTAssertFalse(FileTools.exists(Paths.boundsData))
        Folders.ensure(Paths.tools)
        defer { FileTools.removeIfPresent(Paths.boundsData) }
        let whole = ZipFixture.whole(bytes: 1_100_000)
        for (pack, isRead) in [(whole, true), (whole.prefix(1_050_000), false)] {
            try FileTools.write(pack, to: Paths.boundsData)
            XCTAssertEqual(index(context()).contains("--bounds=\(Paths.boundsData.path)"), isRead)
        }
    }

    private func index(_ build: BuildContext) -> [String] {
        MapOptions(recipe: build.recipe, copyright: nil).index()
    }
}

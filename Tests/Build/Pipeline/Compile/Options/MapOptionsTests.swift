import XCTest

@testable import kmap

final class MapOptionsTests: MapOptionsTestCase {
    func testTheIndexReadsTheBoundariesWhereTheyAreInstalled() throws {
        XCTAssertEqual(index(context { $0.searchIndex = false }), [])
        let had = FileTools.exists(Paths.boundsData)
        if !had {
            Paths.ensure(Paths.tools)
            try FileTools.write(Data("bounds".utf8), to: Paths.boundsData)
        }
        defer { if !had { FileTools.removeIfPresent(Paths.boundsData) } }
        XCTAssertTrue(index(context()).contains("--bounds=\(Paths.boundsData.path)"))
    }

    private func index(_ build: BuildContext) -> [String] {
        MapOptions(recipe: build.recipe, copyright: nil).index()
    }
}

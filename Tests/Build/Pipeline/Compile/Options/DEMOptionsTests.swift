import XCTest

@testable import kmap

final class DEMOptionsTests: ReliefTestCase {
    func testTheDEMCellsGoRelativeToWhereMkgmapRuns() {
        let work = URL(fileURLWithPath: "/Volumes/Data/Maps, scratch/monaco", isDirectory: true)
        let cells = work.appendingPathComponent("dem-cells", isDirectory: true)
        XCTAssertEqual(
            DEMOptions.cells([cells], runIn: work.appendingPathComponent("build/gmap", isDirectory: true)),
            "--dem=../../dem-cells"
        )
        XCTAssertEqual(
            DEMOptions.cells([cells], runIn: work.appendingPathComponent("build", isDirectory: true)),
            "--dem=../dem-cells"
        )
    }

    func testTheOutlineIsPassedWhereThereIsOne() throws {
        let build = context(), relief = Relief(build.recipe), options = DEMOptions(recipe: build.recipe, relief: relief)
        let cells = [URL(fileURLWithPath: "/dem")], here = build.recipe.workDirectory
        FileTools.removeIfPresent(relief.outline.file)
        XCTAssertFalse(options.all(cells, runIn: here).contains { $0.hasPrefix("--dem-poly=") })
        Paths.ensure(here)
        try FileTools.write(Data(), to: relief.outline.file)
        defer { FileTools.removeIfPresent(relief.outline.file) }
        XCTAssertTrue(options.all(cells, runIn: here).contains("--dem-poly=\(relief.outline.file.nativePath)"))
    }
}

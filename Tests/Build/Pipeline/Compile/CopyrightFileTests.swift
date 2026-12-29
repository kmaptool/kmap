import XCTest

@testable import kmap

final class CopyrightFileTests: ReliefTestCase {
    /// Their licences require it.
    func testTheMapCreditsTheSourcesItWasMadeFrom() throws {
        try plant("COP3", ["N44E034"])
        var recipe = context("copernicus1,copernicus3", workRoot: try scratchFolder()).recipe
        recipe.demLayer = true
        Folders.ensure(recipe.workDirectory)
        let build = PipelineFixture.context(recipe)
        let file = try XCTUnwrap(CopyrightFile(context: build, relief: Relief(build)).write())
        let text = try String(contentsOf: file, encoding: .utf8)
        XCTAssertTrue(text.contains("Elevation: copernicus3"), text)
    }
}

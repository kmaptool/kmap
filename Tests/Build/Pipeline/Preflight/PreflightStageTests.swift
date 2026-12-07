import XCTest

@testable import kmap

final class PreflightStageTests: XCTestCase {
    func testABadRecipeStopsBeforeAnythingIsKeptOrMade() async throws {
        let build = PipelineFixture.context(workRoot: try scratchFolder()) {
            $0.codePage = 1
            $0.familyID = 6301
        }
        let key = BuildRecipe.identityKey(build.recipe.regions)
        let before = build.settings.settings.familyIDs[key]
        do {
            _ = try await PreflightStage(context: build, work: WorkFolder(build), packs: []).run()
            XCTFail("the code page is refused")
        } catch BuildError.unknownCodePage(1) {
        }
        XCTAssertEqual(build.settings.settings.familyIDs[key], before)
        XCTAssertFalse(FileTools.exists(build.recipe.workDirectory))
    }
}

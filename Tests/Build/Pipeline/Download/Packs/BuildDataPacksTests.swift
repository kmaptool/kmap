import XCTest

@testable import kmap

final class BuildDataPacksTests: XCTestCase {
    func testTheRecipeDecidesWhichPacksABuildWants() {
        for (sea, index, packs) in [
            (true, true, [DataPack.sea, .bounds]), (true, false, [.sea]), (false, true, [.bounds]), (false, false, [])
        ] {
            let recipe = PipelineFixture.recipe {
                $0.generateSea = sea
                $0.searchIndex = index
            }
            XCTAssertEqual(BuildDataPacks.wanted(by: recipe), packs)
        }
    }
}

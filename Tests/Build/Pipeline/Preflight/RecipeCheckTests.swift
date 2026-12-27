import XCTest

@testable import kmap

final class RecipeCheckTests: XCTestCase {
    func testACodePageMkgmapDoesNotTakeIsRefusedBeforeTheDownload() {
        let build = PipelineFixture.context { $0.codePage = 1 }
        XCTAssertThrowsError(try RecipeCheck(recipe: build.recipe).run()) { error in
            guard case BuildError.unknownCodePage(1) = error else { return XCTFail("\(error)") }
        }
    }

    func testAFamilyIDOutsideTheRangeIsRefused() {
        let build = PipelineFixture.context { $0.familyID = 70_000 }
        XCTAssertThrowsError(try RecipeCheck(recipe: build.recipe).run()) { error in
            guard case BuildError.familyIDOutOfRange(70_000) = error else { return XCTFail("\(error)") }
        }
    }

    func testAMapNameTheHeaderCannotHoldIsRefusedBeforeTheDownload() {
        let build = PipelineFixture.context { $0.productName = "Карта" }
        XCTAssertThrowsError(try RecipeCheck(recipe: build.recipe).run()) { error in
            guard case BuildError.badProductName = error else { return XCTFail("\(error)") }
        }
    }

    func testAnElevationSourceKmapDoesNotHaveIsRefused() throws {
        let build = PipelineFixture.context {
            $0.demLayer = true
            $0.demSources = "srtm1,view3"
        }
        XCTAssertThrowsError(try RecipeCheck(recipe: build.recipe).run()) { error in
            guard case BuildError.unknownElevationSource("srtm1") = error else { return XCTFail("\(error)") }
        }
        let none = PipelineFixture.context {
            $0.demLayer = true
            $0.demSources = " , "
        }
        XCTAssertThrowsError(try RecipeCheck(recipe: none.recipe).run()) { error in
            guard case BuildError.noElevationSource = error else { return XCTFail("\(error)") }
        }
        // Not read by a map with no relief.
        let flat = PipelineFixture.context {
            $0.demLayer = false
            $0.contours = false
            $0.demSources = "srtm1,view3"
        }
        try RecipeCheck(recipe: flat.recipe).run()
    }
}

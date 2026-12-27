import XCTest

@testable import kmap

final class RecipeSummaryTests: XCTestCase {
    func testTheLogSaysWhatTheBuildIsOf() {
        let build = PipelineFixture.context()
        RecipeSummary(context: build).run()
        let lines = texts(build)
        for start in ["region:", "bbox:", "style:", "product:", "options:", "levels:", "work:", "output:"] {
            XCTAssertTrue(lines.contains { $0.hasPrefix(start) }, start)
        }
    }

    func testHouseNumbersWithoutTheIndexAreSaidToBeLeftOut() {
        let build = PipelineFixture.context {
            $0.houseNumbers = true
            $0.searchIndex = false
        }
        RecipeSummary(context: build).run()
        XCTAssertTrue(texts(build).contains { $0.hasPrefix("house numbers left out") })
    }

    func testCustomPOIsInAPageWithoutATableAreSaidToBeLeftOut() {
        for (page, isSaid) in [(CodePage.arabic, true), (CodePage.cyrillic, false)] {
            let build = PipelineFixture.context {
                $0.customPOIs = true
                $0.codePage = page
            }
            RecipeSummary(context: build).run()
            XCTAssertEqual(texts(build).contains { $0.hasPrefix("no custom POIs") }, isSaid, "\(page)")
        }
    }

    private func texts(_ build: BuildContext) -> [String] {
        build.log.snapshot().map(\.text)
    }
}

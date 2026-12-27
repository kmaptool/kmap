import XCTest

@testable import kmap

final class AnnotateScopeTests: XCTestCase {
    private func scope(_ change: @escaping (inout BuildRecipe) -> Void) -> AnnotateScope {
        AnnotateScope(
            recipe: PipelineFixture.recipe {
                $0.codePage = CodePage.utf8
                $0.descriptions = .off
                $0.healRoadEnds = false
                $0.hidden = []
                change(&$0)
            }
        )
    }

    func testTheRepairNeedsAMapWithRoutes() {
        for (heals, routable) in [(true, true), (true, false), (false, true)] {
            let scope = scope {
                $0.healRoadEnds = heals
                $0.routable = routable
            }
            XCTAssertEqual(scope.repairsRoads, heals && routable)
        }
    }

    func testNothingIsRepairedWithinNoDistance() {
        let scope = scope {
            $0.healRoadEnds = true
            $0.routable = true
            $0.healRadius = 0
        }
        XCTAssertFalse(scope.repairsRoads)
    }

    func testAMapInUTF8HasEveryCharacter() {
        XCTAssertFalse(scope { _ in }.cleansLabels)
        XCTAssertTrue(scope { $0.codePage = CodePage.cyrillic }.cleansLabels)
    }

    func testTheTitleIsOfTheWorkAskedFor() {
        XCTAssertEqual(scope { _ in }.title, "marking places mapped twice")
        XCTAssertEqual(
            scope { $0.codePage = CodePage.cyrillic }.title,
            "taking out of labels what the code page lacks"
        )
        XCTAssertEqual(scope { $0.descriptions = .street }.title, "removing descriptions that only repeat the name")
    }
}

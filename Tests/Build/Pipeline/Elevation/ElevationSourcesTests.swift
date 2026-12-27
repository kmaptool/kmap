import XCTest

@testable import kmap

final class ElevationSourcesTests: ReliefTestCase {
    func testTheFetchesFollowTheRecipesOrder() {
        XCTAssertEqual(steps("view1,fabdem1"), ["view1", "fabdem1"])
        XCTAssertEqual(steps(" View1,view3,,copernicus1"), ["view1+view3", "copernicus1"])
        XCTAssertEqual(steps("view1,gedtm1,view3"), ["view1", "gedtm1", "view3"])
        XCTAssertEqual(steps("view7,unknown,copernicus3"), ["copernicus3"])
    }

    func testASourceIsLeftWhatThoseBeforeItLack() throws {
        try plant("COP1", ["N44E034"])
        try plant("VIEW1", ["N44E035"])
        let sources = ElevationSources(DEMSourceList("copernicus1,view1,copernicus3"))
        let cells = [cell(44, 34), cell(44, 35), cell(45, 34)]
        XCTAssertEqual(sources.left(cells, to: CopernicusDEM.glo30), cells)
        XCTAssertEqual(sources.left(cells, to: ViewfinderDEM.oneArcSecond), [cell(44, 35), cell(45, 34)])
        XCTAssertEqual(sources.left(cells, to: CopernicusDEM.glo90), [cell(45, 34)])
    }

    private func steps(_ sources: String) -> [String] {
        ElevationSources(DEMSourceList(sources)).steps.map { step in
            switch step {
            case .tiled(let source): source.sourceID
            case .gedtm(let source): source.sourceID
            case .viewfinder(let first, let others): ([first] + others).map(\.sourceID).joined(separator: "+")
            }
        }
    }
}

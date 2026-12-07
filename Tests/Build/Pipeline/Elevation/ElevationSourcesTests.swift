import XCTest

@testable import kmap

final class ElevationSourcesTests: ReliefTestCase {
    func testTheFetchesFollowTheRecipesOrder() {
        XCTAssertEqual(steps("view1,fabdem1"), ["view1", "fabdem1"])
        XCTAssertEqual(steps(" View1,view3,,copernicus1"), ["view1+3", "copernicus1"])
        XCTAssertEqual(steps("view1,gedtm1,view3"), ["view1", "gedtm1", "view3"])
        XCTAssertEqual(steps("view7,unknown,copernicus3"), ["copernicus3"])
    }

    func testASourceIsLeftWhatThoseBeforeItLack() throws {
        try plant("COP1", ["N44E034"])
        try plant("VIEW1", ["N44E035"])
        let sources = ElevationSources("copernicus1,view1,copernicus3"),
            cells = [(lat: 44, lon: 34), (44, 35), (45, 34)]
        XCTAssertEqual(sources.left(cells, to: "copernicus1").count, 3)
        XCTAssertEqual(sources.left(cells, to: "view1").map(\.lon), [35, 34])
        XCTAssertEqual(sources.left(cells, to: "copernicus3").map(\.lat), [45])
    }

    private func steps(_ sources: String) -> [String] {
        ElevationSources(sources).steps.map { step in
            switch step {
            case .direct(let source): source.sourceID
            case .viewfinder(let resolutions): "view" + resolutions.map(String.init).joined(separator: "+")
            }
        }
    }
}

import XCTest

@testable import kmap

final class StageWeightsTests: XCTestCase {
    private let weights = StageWeights.measured

    func testTheWeightsAddUpToAWholeBuild() {
        // Or a finished build stops short of the end or claims to be past it.
        let whole = StageID.allCases.reduce(0) { $0 + weights[$1] }
        XCTAssertEqual(whole, 1, accuracy: 1e-9)
    }

    func testTheCompileOutweighsTheSplitAndTheDownloadTheCopy() {
        XCTAssertGreaterThan(weights[.compile], weights[.split])
        XCTAssertGreaterThan(weights[.download], weights[.collect])
    }

    func testAStageTheTableDoesNotNameHasNoShare() {
        XCTAssertEqual(StageWeights(shares: [:])[.compile], 0)
    }
}

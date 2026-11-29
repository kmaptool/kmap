import XCTest

@testable import kmap

final class ElevationFetchTests: XCTestCase {
    /// Mid-Pacific, so no real cache holds it.
    private let sea = "S10W140"

    func testViewfinderFetchesWhereAnArchiveIsFirstToOffer() {
        XCTAssertTrue(BuildPipeline.viewfinderFetches(sea, resolutions: [1, 3]) { $0 == 3 })
        XCTAssertFalse(BuildPipeline.viewfinderFetches(sea, resolutions: [1, 3]) { _ in false })
        XCTAssertFalse(BuildPipeline.viewfinderFetches(sea, resolutions: []) { _ in true })
    }
}

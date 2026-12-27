import XCTest

@testable import kmap

final class LongitudeStepsTests: XCTestCase {
    /// By the widths of published tiles: 3600, 2400, 1800, 1200, 720 and 360 samples a row.
    func testTheStepGrowsToThePoles() {
        let north = [0: 1, 49: 1, 50: 2, 59: 2, 60: 2, 69: 2, 70: 3, 79: 3, 80: 5, 84: 5, 85: 10, 89: 10]
        for (lat, lines) in north {
            XCTAssertEqual(LongitudeSteps.copernicus.linesPastTheSamples(of: cell(lat, 10)), lines, "\(lat)")
            XCTAssertEqual(LongitudeSteps.copernicus.linesPastTheSamples(of: cell(-lat - 1, 10)), lines, "\(-lat - 1)")
        }
    }

    func testAnEvenGridHasItsLastSampleBesideTheEdge() {
        for lat in [0, 55, 75, -89] { XCTAssertEqual(LongitudeSteps.even.linesPastTheSamples(of: cell(lat, 10)), 1) }
    }
}

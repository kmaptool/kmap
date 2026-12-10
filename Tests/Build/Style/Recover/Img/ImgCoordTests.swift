import XCTest

@testable import kmap

final class ImgCoordTests: XCTestCase {
    func testOnlyAnElementWhollyPast180IsBroughtRound() {
        let half = Int32(1 << 23), turn = Int32(1 << 24)
        func lons(_ values: [Int32]) -> [Int32] {
            ImgCoord.broughtRound(values.map { ImgCoord(lat: 7, lon: $0) }).map(\.lon)
        }
        XCTAssertEqual(lons([half + 5, half + 9]), [half + 5 - turn, half + 9 - turn])
        XCTAssertEqual(lons([half, half + 9]), [-half, half + 9 - turn], "from the line on")
        XCTAssertEqual(lons([-half - 5, -half - 9]), [turn - half - 5, turn - half - 9])
        XCTAssertEqual(lons([half - 5, half + 9]), [half - 5, half + 9], "across the line")
        XCTAssertEqual(lons([half, half]), [half, half], "on the line")
        XCTAssertEqual(lons([100, 200]), [100, 200])
        XCTAssertEqual(lons([]), [])
    }
}

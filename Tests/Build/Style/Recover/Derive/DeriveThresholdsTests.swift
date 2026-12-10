import XCTest

@testable import kmap

final class DeriveThresholdsTests: DeriveTestCase {
    func testAZoomSeenOnceIsNotABand() {
        var seed: Int64 = 0
        var yard = forCode(.area, 0x25, seed: &seed, [(["power": "substation"], 10)])
        for (n, id) in yard.sources.keys.sorted().enumerated() {
            yard.sourceZoom[id] = n == 0 ? 18 : 24
        }
        yard.resolutions = [18: 1, 24: 9]
        let report = derive(["A25": yard])
        XCTAssertTrue(report.sheet.contains("[0x25 resolution 24-24]"), report.sheet)
    }
}

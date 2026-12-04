import XCTest

@testable import kmap

final class BusStopPassTests: RuleTestCase {
    private let stop = "highway=bus_stop | railway=tram_stop [0x2f17 resolution 24]"
    private let platform = "public_transport=platform & (mkgmap:line2poi=true) [0x2f17 resolution 24]"

    func testABusStopIsReadBeforeAPlatform() throws {
        let rules = try run(BusStopPass(), on: "a=b\n\(platform)\nc=d\n\(stop)\ne=f", in: "points")
        XCTAssertEqual(rules, "a=b\n\(stop)\n\(platform)\nc=d\ne=f")
    }

    func testTheRightOrderAndAMissingRuleAreLeftAlone() throws {
        for stock in ["\(stop)\n\(platform)", stop, platform] {
            XCTAssertEqual(try run(BusStopPass(), on: stock, in: "points"), stock)
        }
        XCTAssertTrue(log.snapshot().isEmpty)
    }
}

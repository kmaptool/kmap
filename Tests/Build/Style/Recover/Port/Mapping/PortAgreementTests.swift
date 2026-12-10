import XCTest

@testable import kmap

final class PortAgreementTests: PortTestCase {
    /// Their 0x2f08 is a bus stop, ours a station.
    func testTheirNumberAgreesOnlyWhereItMeansTheSame() throws {
        let rules = try index(
            points: """
                highway=bus_stop [0x2f17 resolution 24]
                railway=station [0x2f08 resolution 22]
                railway=halt [0x2f08 resolution 23]
                amenity=bus_station [0x2f08 resolution 24]
                """
        )
        let evidence = [
            "highway=bus_stop": ["P2f08": 20_000],
            "amenity=bus_station": ["P2f08": 280],
            "railway=station": ["P2f17": 640],
            "railway=halt": ["P2f17": 620]
        ]
        let ported = PortMapping(codesByTag: evidence, rules: rules).ported()
        XCTAssertEqual(ported.first(where: { $0.ours == 0x2f08 })?.theirs, 0x2f17)
        XCTAssertEqual(ported.first(where: { $0.ours == 0x2f17 })?.theirs, 0x2f08)
    }

    func testTheirNumberAgreesWithOurFallback() throws {
        let rules = try index(
            points: """
                tourism=viewpoint [0x2c04 resolution 24]
                tourism=viewpoint & historic=* [0x2c0d resolution 24]
                tourism=* & tourism!=no [0x2c0d resolution 24]
                """
        )
        let evidence = [
            "tourism=viewpoint": ["P6600": 400],
            "tourism=yes": ["P2c0d": 120]
        ]
        let ported = PortMapping(codesByTag: evidence, rules: rules).ported()
        XCTAssertEqual(ported.first(where: { $0.ours == 0x2c0d })?.theirs, 0x2c0d)
    }
}

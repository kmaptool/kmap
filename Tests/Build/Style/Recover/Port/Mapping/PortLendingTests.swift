import XCTest

@testable import kmap

final class PortLendingTests: PortTestCase {
    func testAGradeWearsItsParentsPicture() throws {
        let rules = try index(
            lines: """
                highway=via_ferrata & via_ferrata_scale ~ '3[+-]?' [0x3a resolution 22]
                highway=via_ferrata [0x37 resolution 22]
                """
        )
        let evidence = ["highway=via_ferrata": ["L1210c": 40, "L1210b": 30]]
        let ported = PortMapping(
            codesByTag: evidence,
            rules: rules,
            theirZooms: ["L1210c": [24: 40], "L1210b": [22: 30]]
        ).ported()
        let parent = try XCTUnwrap(ported.first { $0.ours == 0x37 })
        XCTAssertEqual(ported.first { $0.ours == 0x3a }?.theirs, parent.theirs)
    }

    func testTheirClimberMarksTheViaFerrataEnds() throws {
        let rules = try index(
            points: "sport=climbing [0x2c0e resolution 24]\nkmap:ferrata_end=yes [0x660a resolution 22 continue]\n"
        )
        let ported = PortMapping(codesByTag: ["sport=climbing": ["P2c0e": 40]], rules: rules).ported()
        XCTAssertEqual(ported.first { $0.ours == 0x660a }?.theirs, 0x2c0e)
    }

    func testASportsCentreIsNoClimberForTheEnds() throws {
        let rules = try index(
            points: """
                sport=climbing & leisure=sports_centre [0x2c0e resolution 24]
                kmap:ferrata_end=yes [0x660a resolution 22 continue]
                """
        )
        let ported = PortMapping(codesByTag: ["leisure=sports_centre": ["P2d0a": 300]], rules: rules).ported()
        XCTAssertNil(ported.first { $0.ours == 0x660a })
    }
}

import XCTest

@testable import kmap

final class PeakLabelPassTests: RuleTestCase {
    private let stock = "natural=peak {name '${name|def:}${ele|height:m=>ft|def:}'} [0x6616 resolution 24]\n"

    func testANameAndAHeightInMetresHaveASpaceBetweenThem() throws {
        let metres = try run(SummitHeightPass(), on: stock, in: "points")
        XCTAssertFalse(metres.contains("ft"))
        XCTAssertEqual(
            try run(PeakLabelPass(), on: metres, in: "points"),
            """
            natural=peak & name=* & ele=* {name '${name} ${ele}'} [0x6616 resolution 24]
            natural=peak & name=* {name '${name}'} [0x6616 resolution 24]
            natural=peak & ele=* {name '${ele}'} [0x6616 resolution 24]
            natural=peak [0x6616 resolution 24]

            """
        )
        XCTAssertEqual(log.snapshot().count, 2)
    }

    /// As inc/name gives a label once.
    func testTheHeightOfANumberedSummitGoesAheadOfTheNameRules() throws {
        let metres = try run(SummitHeightPass(), on: "include 'inc/name';\n" + stock, in: "points")
        let rules = try run(PeakLabelPass(), on: metres, in: "points")
        XCTAssertLessThan(
            try XCTUnwrap(
                rules.range(
                    of:
                        "(natural=peak | natural=volcano) & ref=* & ele=* { name '${ref} ${name} ${ele}' | '${ref} ${ele}' }"
                )
            ).lowerBound,
            try XCTUnwrap(rules.range(of: "include 'inc/name'")).lowerBound
        )
    }
}

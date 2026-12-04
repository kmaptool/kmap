import XCTest

@testable import kmap

final class IconRepairPassTests: RuleTestCase {
    private let wrong = [
        "amenity=telephone [0x2f12 ", "amenity=emergency_phone [0x2f12 ", "historic=memorial [0x2c02 ",
        "amenity=recycling [0x2f15 ", "amenity=taxi [0x2f17 ", "amenity=charging_station [0x2f01 ",
        "amenity=ferry_terminal [0x2f08 ", "amenity=arts_centre [0x2c04 ", "shop=furniture [0x2e09 ",
        "shop=boat [0x2f09 "
    ]
    private let right = [
        "amenity=telephone [0x2f18 ", "amenity=emergency_phone [0x2f16 ", "historic=memorial [0x2c12 ",
        "amenity=recycling [0x661a ", "amenity=taxi [0x2f19 ", "amenity=charging_station [0x2f1a ",
        "amenity=ferry_terminal [0x2f09 ", "amenity=arts_centre [0x2d01 ", "shop=furniture [0x2e0c ",
        "shop=boat [0x2e0c "
    ]

    func testEveryIconIsThatOfItsKind() throws {
        let stock = wrong.map { $0 + "resolution 22]  # a note\n" }.joined()
        let rules = try run(IconRepairPass(words: english), on: stock, in: "points")
        for (old, new) in zip(wrong, right) {
            XCTAssertFalse(rules.contains(old), old)
            XCTAssertTrue(rules.contains(new + "resolution 22]  # a note"), new)
        }
        XCTAssertEqual(warnings, [])
    }

    func testARuleThatIsNotThereIsNamed() throws {
        _ = try run(IconRepairPass(words: english), on: "amenity=taxi [0x2f19 resolution 22]", in: "points")
        XCTAssertEqual(warnings.count, wrong.count - 1, "the taxi is as it should be")
        XCTAssertFalse(warnings.contains { $0.contains("taxi") })
    }

    /// mkgmap refuses a type in `<finalize>`.
    func testStationsAndEmergencyPhonesGoAheadOfFinalize() throws {
        let rules = try run(IconRepairPass(words: english), on: "a=b [0x01]\n\n<finalize>\nname\n", in: "points")
        let finalize = try XCTUnwrap(rules.range(of: "<finalize>"))
        for rule in ["aerialway=station { name", "emergency=phone [0x2f16 "] {
            XCTAssertLessThan(try XCTUnwrap(rules.range(of: rule), rule).lowerBound, finalize.lowerBound)
        }
    }

    /// The redirects come after the pass.
    func testTheRedirectsAimAtTheSameIcons() {
        for rule in [
            "+ amenity=prison [0x661a ", "+ landuse=meadow | landuse=grass [0x55 ", "+ tourism=attraction [0x2c0d ",
            "+ tourism=artwork [0x2c0d ", "+ amenity=conference_centre [0x661a ",
            "+ amenity=convention_center [0x661a ",
            "- sport=airport"
        ] { XCTAssertTrue(StyleAssets.iconRedirects.contains(rule), rule) }
        XCTAssertFalse(StyleAssets.iconRedirects.contains("+ sport=airport"), "drawn by its aeroway tags")
        for line in StyleAssets.iconRedirects.components(separatedBy: "\n") where line.hasPrefix("+ ") {
            XCTAssertFalse(line.contains(RuleReassignment.mark), "reads as aimed by hand: \(line)")
        }
    }
}

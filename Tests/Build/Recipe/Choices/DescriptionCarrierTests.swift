import XCTest

@testable import kmap

final class DescriptionCarrierTests: RecipeTestCase {
    func testEachDescriptionCarrierNamesTheTagMkgmapWritesItTo() {
        XCTAssertNil(DescriptionCarrier.off.tag)
        // Drawn on the map, not in a field.
        XCTAssertNil(DescriptionCarrier.inName.tag)
        XCTAssertEqual(DescriptionCarrier.phone.tag, "mkgmap:phone")
        XCTAssertEqual(DescriptionCarrier.street.tag, "mkgmap:street")
        XCTAssertEqual(DescriptionCarrier.region.tag, "mkgmap:region")
        XCTAssertEqual(DescriptionCarrier.postcode.tag, "mkgmap:postal_code")
        for carrier in DescriptionCarrier.allCases {
            XCTAssertEqual(DescriptionCarrier(rawValue: carrier.rawValue), carrier)
            XCTAssertFalse(carrier.label.isEmpty)
        }
    }
}

import XCTest

@testable import kmap

final class HideableCatalogueParserTests: XCTestCase {
    func testAnEntryHasItsCategoryTagAndEveryRule() throws {
        let text = """
            # a note
            @@ Shops
            [shop-car] Car dealer
            tag: shop=car
            points: shop=car [0x2f07 resolution 24]
            points: shop=car & name=* [0x2f08 resolution 24]

            @@ Tourism
            [tourism-hotel] Hotel
            tag: tourism=hotel
            points: tourism=hotel [0x2b01 resolution 24]
            """
        for text in [text, text.replacingOccurrences(of: "\n", with: "\r\n")] {
            let found = HideableCatalogueParser.parse(text)
            XCTAssertEqual(found.map(\.id), ["shop-car", "tourism-hotel"])
            XCTAssertEqual(found.map(\.category), ["Shops", "Tourism"])
            let shop = try XCTUnwrap(found.first)
            XCTAssertEqual(shop.name, "Car dealer")
            XCTAssertEqual(shop.tag, "shop=car")
            XCTAssertEqual(
                shop.substitutions.map(\.old),
                ["shop=car [0x2f07 resolution 24]", "shop=car & name=* [0x2f08 resolution 24]"]
            )
            XCTAssertTrue(shop.substitutions.allSatisfy { $0.file == "points" && !$0.new.contains("[0x") })
        }
    }

    func testAnEntryWithoutARuleIsLeftOut() {
        XCTAssertTrue(HideableCatalogueParser.parse("@@ Shops\n[shop-car] Car dealer\ntag: shop=car\n").isEmpty)
    }

    func testTheTagIsOfItsOwnEntryAndDecidesWhatIsDeleted() throws {
        let found = HideableCatalogueParser.parse(
            """
            [a] A
            tag: shop=car
            points: building=yes & shop=car [0x2f07 resolution 24]
            [b] B
            points: building=yes [0x2f08 resolution 24]
            """
        )
        XCTAssertEqual(found.map(\.tag), ["shop=car", nil])
        XCTAssertEqual(
            found.flatMap { $0.substitutions.map(\.new) },
            [
                "building=yes & shop=car {delete shop; delete cuisine}  # kmap: hidden",
                "building=yes {delete building; delete cuisine}  # kmap: hidden"
            ]
        )
    }
}

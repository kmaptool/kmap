import XCTest

@testable import kmap

final class RegionCodePageTests: RecipeTestCase {
    func testACyrillicCountryIsSuggestedItsOwnCodePage() {
        for id in ["russia", "ukraine", "belarus", "serbia", "mongolia"] {
            XCTAssertEqual(RegionCodePage.suggested(for: region(id, id), in: nil), 1251, id)
        }
        for id in ["germany", "france", "australia", "japan"] {
            XCTAssertEqual(RegionCodePage.suggested(for: region(id, id), in: nil), 1252, id)
        }
    }

    func testASubRegionIsJudgedByItsParentRatherThanByItsOwnName() throws {
        // By the parent: the id of a sub-region does not give the alphabet.
        let data = try JSONSerialization.data(withJSONObject: [
            "features": [
                ["properties": ["id": "russia", "name": "Russia"]],
                [
                    "properties": [
                        "id": "child-region", "name": "Child Region",
                        "parent": "russia"
                    ]
                ]
            ]
        ])
        let index = RegionIndex()
        try index.parse(data)
        let child = try XCTUnwrap(index.region("child-region"))
        XCTAssertEqual(RegionCodePage.suggested(for: child, in: index), 1251)
        XCTAssertEqual(RegionCodePage.suggested(for: child, in: nil), 1252)
    }

    func testTheParentWalkStopsRatherThanFollowingACircle() throws {
        let data = try JSONSerialization.data(withJSONObject: [
            "features": [
                ["properties": ["id": "top", "name": "Top"]],
                ["properties": ["id": "a", "name": "A", "parent": "b"]],
                ["properties": ["id": "b", "name": "B", "parent": "a"]]
            ]
        ])
        let index = RegionIndex()
        try index.parse(data)
        XCTAssertEqual(RegionCodePage.suggested(for: index.region("b")!, in: index), 1252)
    }

    func testWithoutAnIndexTheCountryInTheIDDecides() {
        for (id, page) in [("europe/ukraine", CodePage.cyrillic), ("europe/france", CodePage.westernEuropean)] {
            let region = Region(id: id, name: id, parentID: nil, pbfURL: nil, bbox: .empty, boxes: [])
            XCTAssertEqual(RegionCodePage.suggested(for: region, in: nil), page, id)
        }
    }
}

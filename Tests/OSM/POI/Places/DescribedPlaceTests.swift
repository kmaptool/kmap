import XCTest

@testable import kmap

final class DescribedPlaceTests: XCTestCase {
    private func place(
        _ id: PlaceID,
        lat: Double = 1,
        _ name: String = "Mill",
        _ words: String = "old"
    ) -> DescribedPlace {
        DescribedPlace(id: id, lat: lat, lon: 2, text: PlaceText(name: name, description: words))
    }

    func testAnObjectOf2ExtractsIsWrittenOnce() {
        let found = DescribedPlace.unique([
            place(.node(1)), place(.node(1), lat: 1.5, "Mill", "new"), place(.way(1), lat: 3)
        ])
        XCTAssertEqual(found.map(\.id), [.node(1), .way(1)])
        XCTAssertEqual(found[0].text.description, "old")
    }

    func testOnlyTheSameTextIn1PlaceIsTheSameObject() {
        let found = DescribedPlace.unique([
            place(.node(1)), place(.node(2)), place(.node(3), "Mill", "new"), place(.node(4), "Dam"),
            place(.node(5), lat: 1.000_001)
        ])
        XCTAssertEqual(found.map(\.id), [.node(1), .node(3), .node(4), .node(5)])
    }
}

import XCTest

@testable import kmap

final class TagMeaningTests: XCTestCase {
    func testTheMostTellingKeyWins() {
        XCTAssertEqual(TagMeaning.of(["building": "yes", "amenity": "school", "name": "No 5"]), "amenity=school")
        XCTAssertEqual(TagMeaning.of(["natural": "wood", "highway": "track"]), "highway=track")
    }

    func testAnObjectWithNoTellingKeyMeansNothing() {
        XCTAssertNil(TagMeaning.of(["name": "Somewhere", "type": "multipolygon"]))
        XCTAssertNil(TagMeaning.of([:]))
    }

    func testAnEmptyValueIsSkippedForTheNextKey() {
        XCTAssertEqual(TagMeaning.of(["highway": "", "waterway": "stream"]), "waterway=stream")
    }

    func testEveryKeyIsMeaningful() {
        XCTAssertEqual(TagMeaning.meaningful.count, TagMeaning.keys.count)
        XCTAssertFalse(TagMeaning.meaningful.contains(TagMeaning.relationTypeKey))
    }
}

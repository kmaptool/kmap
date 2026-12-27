import XCTest

@testable import kmap

final class KindNamesTests: XCTestCase {
    /// The hide list has plurals.
    func testAnUnnamedPointIsNamedInTheSingular() {
        XCTAssertEqual(KindNames.russian(key: "man_made", value: "lighthouse"), "Маяк")
        XCTAssertEqual(KindNames.russian(key: "leisure", value: "slipway"), "Спуск для лодок")
    }

    func testAKindUnnamedOnTheMapIsNamedInTheFileOnly() {
        for (key, value, name) in [("waterway", "waterfall", "Водопад"), ("place", "house", "Дом")] {
            XCTAssertEqual(KindNames.name(key: key, value: value, language: "ru"), name)
            XCTAssertNil(KindNames.russian(key: key, value: value), "a description on the map stays")
        }
        XCTAssertEqual(KindNames.name(key: "waterway", value: "waterfall", language: "en"), "waterfall")
    }
}

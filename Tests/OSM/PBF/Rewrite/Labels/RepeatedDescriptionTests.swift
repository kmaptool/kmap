import XCTest

@testable import kmap

final class RepeatedDescriptionTests: XCTestCase {
    func testADescriptionRepeatingTheNameIsDropped() {
        func dropped(_ tags: [(String, String)]) -> [(String, String)] {
            var copy = tags
            _ = RepeatedDescription.drop(from: &copy, keepsKind: false)
            return copy
        }
        XCTAssertEqual(dropped([("name", "Родник"), ("description", " родник ")]).count, 1)
        XCTAssertEqual(dropped([("name", "Родник"), ("description", "Родник.")]).count, 1)
        XCTAssertEqual(dropped([("name", "Кафе 24/7"), ("description", "Кафе 24 / 7")]).count, 1)
        XCTAssertEqual(dropped([("name", "Родник"), ("description", "")]).count, 1)
        XCTAssertEqual(dropped([("name", "Родник"), ("description", "вода круглый год")]).count, 2)
        XCTAssertEqual(dropped([("name", "Родник"), ("description", "Родник у дороги")]).count, 2)
        // A dry spring matters on a hike.
        XCTAssertEqual(dropped([("name", "Родник"), ("description", "Родник сух")]).count, 2)
        XCTAssertEqual(dropped([("name", "Кафе"), ("description", "Кафе 24/7")]).count, 2)
        // The label would be "Holy Spring (Spring)".
        XCTAssertEqual(dropped([("name", "Родник Святой"), ("description", "Родник")]).count, 1)
        XCTAssertEqual(dropped([("description", "Родник")]).count, 1)
        XCTAssertEqual(dropped([("name", ""), ("description", "Родник")]).count, 2)
        XCTAssertEqual(dropped([("name:ru", "Родник"), ("description:ru", "Родник")]).count, 1)
        XCTAssertEqual(dropped([("name", "Spring"), ("description:en", "spring")]).count, 1)
        // Whole words only.
        XCTAssertEqual(dropped([("name", "Закрытый пляж"), ("description", "закрыт")]).count, 2)
        XCTAssertEqual(dropped([("name", "Школа №15"), ("description", "1")]).count, 2)
        XCTAssertEqual(dropped([("name", "Кафе Лето"), ("description", "фел")]).count, 2)
        XCTAssertEqual(dropped([("name:ru", "Родник"), ("name", "Spring"), ("description", "Родник")]).count, 2)
        XCTAssertEqual(dropped([("name:ru", "Родник"), ("name", "Spring"), ("description", "Spring")]).count, 2)
        // Without a name the label is the kind, then the ref, unless there is an operator.
        XCTAssertEqual(dropped([("man_made", "water_well"), ("description", "Колодец")]).count, 1)
        XCTAssertEqual(
            dropped([("man_made", "water_well"), ("operator", "Водоканал"), ("description", "Колодец")]).count,
            3
        )
        XCTAssertEqual(
            dropped([("tourism", "hotel"), ("ref", "КРАО"), ("description", "Гостиница")]).count,
            2
        )
        XCTAssertEqual(dropped([("tourism", "hotel"), ("ref", "КРАО"), ("description", "КРАО")]).count, 2)
        XCTAssertEqual(dropped([("tourism", "hotel"), ("ref", "КРАО"), ("description", "у моря")]).count, 3)
        // An open line and a barrier are labelled with their kind beside an operator.
        var pier = [("man_made", "pier"), ("operator", "Порт"), ("description", "Пирс")]
        XCTAssertEqual(RepeatedDescription.drop(from: &pier, keepsKind: true), 1)
        XCTAssertTrue(RepeatedDescription.keepsKind(refs: [1, 2, 3], tags: []))
        XCTAssertFalse(RepeatedDescription.keepsKind(refs: [1, 2, 3, 1], tags: [("amenity", "school")]))
        XCTAssertTrue(RepeatedDescription.keepsKind(refs: [1, 2, 3, 1], tags: [("barrier", "fence")]))
        XCTAssertEqual(
            dropped([
                ("name", "Родник"), ("description", "Родник"),
                ("natural", "spring")
            ]).map(\.0),
            ["name", "natural"]
        )
    }

    /// The kinds have their names in several lists.
    func testAnyKindWithANameIsKnown() {
        for (key, value) in [("natural", "spring"), ("amenity", "parking")] {
            var tags = [(key, value), ("description", KindNames.russian(key: key, value: value) ?? "")]
            XCTAssertEqual(RepeatedDescription.drop(from: &tags, keepsKind: false), 1, value)
        }
    }

    /// The label is then the brand.
    func testABrandTakesThePlaceOfTheKind() {
        var tags = [("tourism", "hotel"), ("brand", "Азимут"), ("description", "Гостиница")]
        XCTAssertEqual(RepeatedDescription.drop(from: &tags, keepsKind: false), 0)
        tags.remove(at: 1)
        XCTAssertEqual(RepeatedDescription.drop(from: &tags, keepsKind: false), 1)
    }

    func testOnlyARingIsNoLine() {
        for (refs, isLine) in [([1, 2, 1], false), ([1, 2], true), ([1], true), ([], true)] as [([Int64], Bool)] {
            XCTAssertEqual(RepeatedDescription.keepsKind(refs: refs, tags: []), isLine, "\(refs)")
        }
        XCTAssertTrue(RepeatedDescription.keepsKind(refs: [1, 2, 1], tags: [("barrier", "fence")]))
    }

    func testTheNameMayBeTheEnglishOne() {
        for key in ["name:en", "int_name"] {
            var tags = [("name", "\u{10D6}\u{10DD}"), (key, "Old Church"), ("description", "Old Church")]
            XCTAssertEqual(RepeatedDescription.drop(from: &tags, keepsKind: false), 1, key)
        }
    }
}

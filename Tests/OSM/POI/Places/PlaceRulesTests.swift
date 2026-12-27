import XCTest

@testable import kmap

final class PlaceRulesTests: XCTestCase {
    private let georgian = "\u{10D6}\u{10DD}\u{10E4}"

    private func place(
        _ tags: [String: String],
        language: String = "en",
        nameOrder: [String] = ["name"],
        codePage: Int = CodePage.westernEuropean
    ) -> PlaceText? {
        let rules = PlaceRules(language: language, nameOrder: nameOrder, codePage: codePage, hidden: HiddenTags([]))
        guard case .place(let text) = rules.answer(tags.merging(["natural": "peak"]) { $1 }) else { return nil }
        return text
    }

    func testTheDescriptionIsInTheOrderOfTheMap() {
        let tags = [
            "name": "Hill", "description": "A view of the whole valley",
            "description:ru": "\u{412}\u{438}\u{434} 1234567",
            "description:en": "The whole valley is in view", "description:de": "Blick auf das ganze Tal"
        ]
        func description(_ language: String, without: String...) -> String? {
            place(tags.filter { !without.contains($0.key) }, language: language, codePage: CodePage.utf8)?.description
        }
        XCTAssertEqual(description("en"), tags["description:en"])
        XCTAssertEqual(description("en", without: "description:en"), tags["description"])
        XCTAssertNil(description("en", without: "description:en", "description"), "in Russian or in German")
        XCTAssertEqual(description("ru"), tags["description:ru"])
        XCTAssertEqual(description("ru", without: "description:ru"), tags["description"])
        XCTAssertEqual(description("ru", without: "description:ru", "description"), tags["description:en"])
        XCTAssertEqual(description("de"), tags["description:de"])
    }

    func testANameThePageLacksGivesWayToTheNext() {
        let view = ["description": "A view of the whole valley"]
        for tag in ["int_name", "name:en"] {
            XCTAssertEqual(place(view.merging(["name": georgian, tag: "Zop"]) { $1 })?.name, "Zop", tag)
        }
        XCTAssertEqual(place(view.merging(["name": georgian]) { $1 })?.name, "peak", "the kind")
        XCTAssertEqual(
            place(view.merging(["name": georgian, "name:en": "Zop"]) { $1 }, codePage: CodePage.utf8)?.name,
            georgian
        )
        XCTAssertEqual(
            place(view.merging(["name": "a", "name:ru": "b"]) { $1 }, nameOrder: ["name:ru", "name"])?.name,
            "b"
        )
    }

    /// It would be question marks alone.
    func testADescriptionThePageLacksIsNone() {
        let text = "\(georgian) \(georgian) \(georgian)"
        XCTAssertNil(place(["name": "Hill", "description": text]))
        XCTAssertEqual(place(["name": "Hill", "description": text], codePage: CodePage.utf8)?.description, text)
    }

    func testAKindThePageLacksInRussianIsInEnglish() {
        let spring = ["natural": "spring", "description": "Cold water in any season"]
        let rules = { PlaceRules(language: "ru", nameOrder: ["name"], codePage: $0, hidden: HiddenTags([])) }
        for (page, name) in [
            (CodePage.westernEuropean, "spring"),
            (CodePage.cyrillic, KindNames.russian(key: "natural", value: "spring"))
        ] {
            guard case .place(let text) = rules(page).answer(spring) else { return XCTFail("cp\(page)") }
            XCTAssertEqual(text.name, name)
        }
    }

    func testAKindOfNoIsNoneAndAKindOfYesIsNamedByItsKey() {
        let rules = PlaceRules(language: "en", nameOrder: ["name"], codePage: CodePage.utf8, hidden: HiddenTags([]))
        func name(_ tags: [String: String]) -> String? {
            guard case .place(let text) = rules.answer(tags.merging(["description": "Closed since 1990"]) { $1 })
            else { return nil }
            return text.name
        }
        XCTAssertEqual(name(["amenity": "no", "historic": "ruins"]), "ruins")
        XCTAssertEqual(name(["mountain_pass": "yes"]), "mountain pass")
        XCTAssertNil(name(["shop": "no"]))
        XCTAssertEqual(KindNames.name(key: "mountain_pass", value: "yes", language: "ru"), "Перевал")
    }

    func testAHiddenObjectIsToldFromOneWithoutADescription() {
        let rules = PlaceRules(
            language: "en",
            nameOrder: ["name"],
            codePage: CodePage.utf8,
            hidden: HiddenTags(["natural=peak"])
        )
        for (tags, isHidden) in [
            (["natural": "peak", "description": "A view of the whole valley"], true), (["natural": "peak"], false)
        ] {
            switch rules.answer(tags) {
            case .hidden: XCTAssertTrue(isHidden)
            case .none: XCTAssertFalse(isHidden)
            default: XCTFail("\(tags)")
            }
        }
    }

    /// As on the map, where only the hidden kind goes.
    func testAnObjectIsHiddenOnlyWithAllItsKinds() {
        func name(_ tags: [String: String], hiding list: String...) -> String? {
            let rules = PlaceRules(
                language: "en",
                nameOrder: ["name"],
                codePage: CodePage.utf8,
                hidden: HiddenTags(list)
            )
            guard case .place(let text) = rules.answer(tags.merging(["description": "Closed since 1990"]) { $1 })
            else { return nil }
            return text.name
        }
        let summit = ["natural": "peak", "tourism": "viewpoint"]
        XCTAssertEqual(name(summit), "peak")
        XCTAssertEqual(name(summit, hiding: "natural=peak"), "viewpoint")
        XCTAssertNil(name(summit, hiding: "natural=peak", "tourism=*"))
        // What it has or is behind is not what it is.
        let school = ["amenity": "school", "barrier": "fence", "internet_access": "wlan"]
        XCTAssertEqual(name(school, hiding: "barrier=*", "internet_access=wlan"), "school")
        // The board is the information.
        let board = ["tourism": "information", "information": "board"]
        XCTAssertNil(name(board, hiding: "tourism=information"))
        XCTAssertEqual(name(["information": "board"], hiding: "tourism=information"), "board")
    }

    /// The water of a spring is what the spring is of.
    func testDrinkingWaterIsMoreOfASpring() {
        let rules = { PlaceRules(language: "en", nameOrder: [], codePage: CodePage.utf8, hidden: HiddenTags($0)) }
        let tags = ["natural": "spring", "amenity": "drinking_water", "description": "Cold in any season"]
        guard case .hidden = rules(["natural=spring"]).answer(tags) else { return XCTFail("carried") }
        guard case .place(let text) = rules(["amenity=drinking_water"]).answer(tags) else { return XCTFail("hidden") }
        XCTAssertEqual(text.name, "spring")
        let cafe = tags.merging(["amenity": "cafe"]) { $1 }
        guard case .place(let text) = rules(["natural=spring"]).answer(cafe) else { return XCTFail("hidden") }
        XCTAssertEqual(text.name, "cafe")
    }

    /// As on the map: `shop=yes` means only that a fuel station has one.
    func testAKindThatTellsMoreOfAHiddenOneGoesWithIt() {
        let rules = PlaceRules(
            language: "en",
            nameOrder: [],
            codePage: CodePage.utf8,
            hidden: HiddenTags(["amenity=fuel", "man_made=water_well"])
        )
        for (tags, name) in [
            (["amenity": "fuel", "shop": "yes"], nil), (["amenity": "fuel", "shop": "kiosk"], "kiosk"),
            (["man_made": "water_well", "natural": "spring"], nil), (["amenity": "cafe", "shop": "yes"], "cafe"),
            (["shop": "yes"], "shop")
        ] as [([String: String], String?)] {
            var found: String?
            if case .place(let text) = rules.answer(tags.merging(["description": "Open at night"]) { $1 }) {
                found = text.name
            }
            XCTAssertEqual(found, name, "\(tags)")
        }
    }

    /// As in the labels of the map: whatever the case and the punctuation, and in any of the names.
    func testADescriptionOfWordsOfTheNameIsNone() {
        for (tags, isNone) in [
            (["name": "The Lighthouse Hostel", "description": "\u{AB}Lighthouse\u{BB} hostel."], true),
            (["name": "Hill", "name:en": "High Hill", "description": "high hill"], true),
            (["description": "Peak."], true), (["ref": "7", "description": "Peak 7"], true),
            (["description": "Peak 7"], false), (["name": "Spring", "description": "closed"], false),
            (["name": "Hut", "description": "Hut 1850"], false),
            (["name": "\u{6e29}\u{6cc9}", "description": "\u{9732}\u{5929}\u{98a8}\u{5442}"], false)
        ] {
            XCTAssertEqual(place(tags, codePage: CodePage.utf8) == nil, isNone, "\(tags)")
        }
    }

    func testADescriptionThatRepeatsTheNameGivesWayToOneThatDoesNot() {
        let tags = ["name": "Hill", "description:en": "Hill", "description": "A view of the whole valley"]
        XCTAssertEqual(place(tags)?.description, "A view of the whole valley")
    }

    func testTheKindOfAnUnnamedPlaceIsNoDescription() {
        let rules = PlaceRules(language: "en", nameOrder: ["name"], codePage: CodePage.utf8, hidden: HiddenTags([]))
        guard
            case .uninformative = rules.answer(["historic": "archaeological_site", "description": "Archaeological site"]
            )
        else { return XCTFail("carried") }
    }

    /// Also one that is not shown: the name on this page is the other.
    func testADescriptionThatRepeatsANameInAnotherLanguageIsNone() {
        let tags = ["name": "Hill", "name:ru": "\u{413}\u{43E}\u{440}\u{430}"]
        let same = tags.merging(["description": "\u{413}\u{43E}\u{440}\u{430}"]) { $1 }
        XCTAssertNil(place(same, codePage: CodePage.cyrillic))
        XCTAssertNotNil(
            place(tags.merging(["description": "\u{41B}\u{435}\u{441}"]) { $1 }, codePage: CodePage.cyrillic)
        )
    }

    /// `information` is a detail of `tourism`, if there is one.
    func testADetailOfNothingIsAKind() {
        let rules = PlaceRules(language: "en", nameOrder: ["name"], codePage: CodePage.utf8, hidden: HiddenTags([]))
        for (tourism, name) in [("no", "guidepost"), ("information", "information")] {
            let tags = ["tourism": tourism, "information": "guidepost", "description": "At the fork"]
            guard case .place(let text) = rules.answer(tags) else { return XCTFail(tourism) }
            XCTAssertEqual(text.name, name)
        }
    }
}

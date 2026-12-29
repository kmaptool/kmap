import XCTest

@testable import kmap

final class VenueTests: PBFTestCase {
    /// The one that stays has no castle on the map.
    func testAnAreaThatIsMoreThanAVenueGoesOnlyForAnotherLikeIt() throws {
        let sight = ("tourism", "attraction"), castle = ("historic", "castle")
        let writer = try PBFWriter(to: path())
        writer.nodes([
            PBFNode(id: 1, lat: 1, lon: 2, tags: [sight]), PBFNode(id: 2, lat: 1, lon: 2, tags: [castle, sight]),
            PBFNode(id: 3, lat: 1, lon: 2, tags: [castle]),
            PBFNode(id: 4, lat: 1, lon: 2, tags: [sight, ("historic", "no")])
        ])
        try writer.finish()
        var nodes = VenueNodes()
        try PBFReader(url: path()).read(into: &nodes)
        let found = nodes.venues.map(\.venue)
        XCTAssertEqual(found.map(\.details), [[], ["historic=castle"], []], "a castle alone is no venue")
        XCTAssertFalse(found[0].covers(found[1]))
        XCTAssertTrue(found[1].covers(found[0]))
        XCTAssertTrue(found[0].covers(found[2]))
        XCTAssertNil(found[1].without(["tourism=attraction"]))
        XCTAssertEqual(found[1].without(["historic=castle"])?.details, [])
    }

    /// A site with a fence and the building with the name are 1 school.
    func testWhatTheMapDoesNotDrawIsNoOtherKind() throws {
        let school = ("amenity", "school"), sight = ("tourism", "attraction")
        let found = try read([
            [school, ("name", "A")],
            [school, ("barrier", "fence"), ("emergency", "yes"), ("historic", "building"), ("leisure", "resort")],
            [school, ("leisure", "playground")], [sight], [sight, ("historic", "building")]
        ])
        XCTAssertEqual(found.map(\.features), [[], [], ["leisure=playground"], [], []])
        XCTAssertEqual(found.last?.details, ["historic=building"], "a sight that is historic has an icon of its own")
        XCTAssertTrue(found[0].covers(found[1]))
        XCTAssertFalse(found[0].covers(found[2]) || found[3].covers(found[4]))
        XCTAssertFalse(found[2].covers(found[0]), "its icon may be that of the playground")
        XCTAssertTrue(found[4].covers(found[3]))
    }

    /// Its icon and its label are by the cuisine, and the Wi-Fi has a point of its own.
    func testAnAreaGoesOnlyForAPlaceThatShowsItsDetails() throws {
        let hotel = ("tourism", "hotel"), net = "internet_access", rio = ("name", "Rio")
        let food = ("amenity", "restaurant"), cafe = ("amenity", "cafe"), pizza = ("cuisine", "pizza")
        for (kept, gone, isCovered) in [
            ([hotel], [hotel, (net, "wlan")], false), ([hotel], [hotel, (net, "customers")], false),
            ([hotel, (net, "wlan")], [hotel, (net, "wlan")], true), ([hotel], [hotel, (net, "no")], true),
            ([food, rio], [food, rio, pizza], false), ([food, rio, pizza], [food, rio], true),
            ([cafe, rio], [cafe, rio, pizza], true), ([cafe], [cafe, pizza], false), ([cafe, pizza], [cafe], true),
            ([cafe, pizza, ("brand", "Zop")], [cafe, ("brand", "Zop")], true),
            ([("amenity", "shelter")], [("amenity", "shelter"), ("shelter_type", "basic_hut")], false),
            ([("amenity", "parking")], [("amenity", "parking"), ("fee", "yes")], false),
            ([("amenity", "parking")], [("amenity", "parking"), ("fee", "no")], true),
            ([("amenity", "toilets")], [("amenity", "toilets"), ("fee", "yes")], true)
        ] as [([(String, String)], [(String, String)], Bool)] {
            let found = try read([kept, gone])
            XCTAssertEqual(found[0].covers(found[1]), isCovered, "\(gone)")
        }
    }

    private func pointRules() throws -> [Substring] {
        try String(contentsOf: RealBaseStyle.preparedDirectory().appendingPathComponent("points"), encoding: .utf8)
            .split(separator: "\n").filter { !$0.hasPrefix("#") }
    }

    func testAnAreaWithAnotherIconStays() throws {
        let food = ("amenity", "restaurant")
        let found = try read([[food], [food, ("sport", "10pin")], [food, ("sport", "tennis")]])
        XCTAssertFalse(found[0].covers(found[1]))
        XCTAssertTrue(found[0].covers(found[2]))
    }

    /// A map may show `name` alone.
    func testANameIsNotCoveredByATranslation() {
        let own = VenueNames(own: "A"), russian = VenueNames(russian: "A")
        XCTAssertFalse(russian.covers(own))
        XCTAssertTrue(own.covers(russian))
    }

    /// Their icon is that of any `healthcare`, but for the pharmacy.
    func testTheMedicalKindsAreThoseOfTheRules() throws {
        let rules = try pointRules()
        let rule = try XCTUnwrap(rules.first { $0.hasPrefix("healthcare=* |") })
        let icon = try XCTUnwrap(rule.firstMatch(of: #/\[0x\w+/#)?.output), kind = #/amenity=\w+/#
        let alike = rules.filter { $0.contains(icon) }.flatMap {
            $0.matches(of: kind).map { String($0.output) }
        }
        XCTAssertEqual(Set(alike).union(["amenity=pharmacy"]), Venue.medical)
    }

    func testAHospitalGoesForOneThatIsMore() throws {
        let hospital = ("healthcare", "hospital"), name = ("name", "A")
        let found = try read([
            [("amenity", "hospital"), hospital, name], [hospital, name], [("healthcare", "clinic"), name],
            [("amenity", "hospital"), ("shop", "bakery"), hospital, name], [("amenity", "hospital"), name]
        ])
        XCTAssertEqual(found.map { found[0].covers($0) }, [true, true, false, false, true])
        XCTAssertFalse(found[1].covers(found[0]) || found[3].covers(found[1]) || found[4].covers(found[1]))
        XCTAssertEqual(Set(found.map(\.group)).count, 1)
    }

    func testAPlaceCoversWhatItShowsAllOf() {
        let tag = "amenity=bank"
        let bare = Venue(tag: tag, name: ""), named = Venue(tag: tag, name: "A")
        let signed = Venue(tag: tag, name: "", cuisine: "S"), told = Venue(tag: tag, name: "", descriptions: ["Told"])
        XCTAssertTrue(named.covers(bare) && named.covers(signed) && signed.covers(bare) && told.covers(bare))
        XCTAssertFalse(bare.covers(named) || bare.covers(signed) || signed.covers(named) || named.covers(told))
        XCTAssertFalse(signed.covers(Venue(tag: tag, name: "", cuisine: "T")))
        XCTAssertFalse(named.covers(Venue(tag: tag, name: "B")))
        let numbered = Venue(tag: tag, name: "", ref: "7")
        XCTAssertTrue(numbered.covers(bare) && numbered.covers(numbered))
        XCTAssertFalse(named.covers(numbered) || numbered.covers(Venue(tag: tag, name: "", ref: "8")))
    }

    /// The label is "Brand: Name", and either alone where the other is missing or the same.
    func testABrandIsNotLost() {
        func fuel(_ name: String, _ brand: String = "", _ firm: String = "") -> Venue {
            Venue(tag: "amenity=fuel", name: name, brand: brand, firm: firm)
        }
        let whole = fuel("7", "B")
        XCTAssertTrue([whole, fuel("7"), fuel("", "B"), fuel(""), fuel("", "", "B")].allSatisfy(whole.covers))
        XCTAssertFalse([fuel("7", "C"), fuel("", "C"), fuel("B")].contains(where: whole.covers))
        XCTAssertFalse(fuel("7").covers(whole) || fuel("7").covers(fuel("", "B")) || fuel("", "B").covers(whole))
        XCTAssertTrue(fuel("B").covers(fuel("", "B")) && fuel("B").covers(fuel("B", "B")))
    }

    /// The label without a name is "Brand (Operator)", or either alone.
    func testAnotherFirmIsAnotherPlace() {
        func bank(_ name: String, _ brand: String = "", _ firm: String = "", _ cuisine: String = "") -> Venue {
            Venue(tag: "amenity=bank", name: name, brand: brand, firm: firm, cuisine: cuisine)
        }
        let area = bank("", "", "O")
        XCTAssertTrue(
            [bank("O"), bank("", "O"), bank("A", "", "O"), bank("A", "B", "O")].allSatisfy { $0.covers(area) }
        )
        XCTAssertFalse([bank(""), bank("A"), bank("", "B"), bank("A", "", "P")].contains { $0.covers(area) })
        XCTAssertFalse(bank("", "B").covers(bank("", "B", "O")))
        XCTAssertTrue(bank("A").covers(bank("A", "", "O")), "no operator beside a name")
        XCTAssertTrue(area.covers(bank("", "", "", "C")) && bank("").covers(bank("")))
        XCTAssertTrue(bank("", "", "O", "C").covers(bank("", "", "O", "D")))
    }

    /// A map shows the name in its own language, and any other where there is none.
    func testAnAreaGoesOnlyForAPlaceWithItsNameInEachLanguage() throws {
        let cafe = ("amenity", "cafe"), a = ("name", "A"), ru = ("name:ru", "R"), en = ("name:en", "E")
        for (kept, gone, isCovered) in [
            ([a], [("name:en", "E")], false), ([a], [("name:en", "A")], true), ([a], [a, en], false),
            ([a, en], [a], true), ([a, ru], [ru], true), ([ru], [a, ru], false), ([en, ru], [en], true),
            ([en, ru], [("name", "R")], false), ([en, ru], [("name:ru", "E")], false),
            ([("name", "R")], [en, ru], false), ([("name", "R")], [ru, en], false), ([a, ru, en], [en, ru, a], true)
        ] as [([(String, String)], [(String, String)], Bool)] {
            let found = try read([[cafe] + kept, [cafe] + gone])
            XCTAssertEqual(found[0].covers(found[1]), isCovered, "\(kept) \(gone)")
        }
    }

    /// The pass over the descriptions drops those that repeat a label.
    func testAnAreaGoesOnlyForAPlaceThatTellsTheSame() throws {
        let cafe = ("amenity", "cafe"), a = ("name", "A b"), text = "description", ru = "description:ru"
        for (kept, gone, isCovered) in [
            ([], [(text, "Old")], false), ([(text, "Old")], [], true), ([(text, "Old")], [(text, "New")], false),
            ([(text, "Old mill!")], [(text, "old mill")], true), ([(text, "Old mill")], [(ru, "Old")], true),
            ([(text, "Old")], [(text, "Old"), (ru, "New")], false), ([a], [a, (text, "A b")], true),
            ([a], [(text, "A b")], true), ([], [(text, "Кафе")], true), ([a], [(text, "Кафе")], true),
            ([a], [a, (text, "Кафе")], false), ([("brand", "Z")], [("brand", "Z"), (text, "Кафе")], false)
        ] as [([(String, String)], [(String, String)], Bool)] {
            let found = try read([[cafe] + kept, [cafe] + gone])
            XCTAssertEqual(found[0].covers(found[1]), isCovered, "\(kept) \(gone)")
        }
    }

    func testOnlyTheTakenKindsAreLost() throws {
        let tags = [
            ("amenity", "restaurant"), ("shop", "bakery"), ("name", "A"), ("name:ru", "R"), ("brand", "B"),
            ("operator", "O"), ("cuisine", "pizza"), ("ref", "7"), ("access", "private"), ("description", "D")
        ]
        let whole = try XCTUnwrap(try read([tags]).first), left = try XCTUnwrap(whole.without(["shop=bakery"]))
        XCTAssertEqual(left.kinds, ["amenity=restaurant"])
        XCTAssertFalse(whole.covers(left))
        XCTAssertTrue(left.covers(try XCTUnwrap(try read([tags.filter { $0.0 != "shop" }]).first)))
    }

    /// The rules for the access of a venue kind are of the kinds that go by it here.
    func testTheKindsLimitedByAccessAreThoseOfTheRules() throws {
        let rules = try String(
            contentsOf: RealBaseStyle.preparedDirectory().appendingPathComponent("points"),
            encoding: .utf8
        )
        let ofAccess = rules.split(separator: "\n").filter {
            !$0.hasPrefix("#") && $0.contains(try! Regex("(^|[ (&|])access *!?="))
        }
        let kinds = Set(
            ofAccess.flatMap { rule in
                rule.matches(of: try! Regex("(amenity|shop|tourism|office|healthcare)=[a-z_]+")).map { String($0.0) }
            }
        )
        XCTAssertEqual(kinds, Venue.limited)
    }

    private func read(_ tags: [[(String, String)]]) throws -> [Venue] {
        let writer = try PBFWriter(to: path())
        writer.nodes(tags.enumerated().map { PBFNode(id: Int64($0) + 1, lat: 1, lon: 2, tags: $1) })
        try writer.finish()
        var nodes = VenueNodes()
        try PBFReader(url: path()).read(into: &nodes)
        return nodes.venues.map(\.venue)
    }
}

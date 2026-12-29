import XCTest

@testable import kmap

final class VenueReaderTests: PBFTestCase {
    private func pointRules() throws -> [Substring] {
        try String(contentsOf: RealBaseStyle.preparedDirectory().appendingPathComponent("points"), encoding: .utf8)
            .split(separator: "\n").filter { !$0.hasPrefix("#") }
    }

    private func read(_ tags: [[(String, String)]]) throws -> [Venue] {
        let writer = try PBFWriter(to: path())
        writer.nodes(tags.enumerated().map { PBFNode(id: Int64($0) + 1, lat: 1, lon: 2, tags: $1) })
        try writer.finish()
        var nodes = VenueNodes()
        try PBFReader(url: path()).read(into: &nodes)
        return nodes.venues.map(\.venue)
    }

    /// The first of the venue keys counts, whatever the order in the file, for a node and for a
    /// way.
    func testAnObjectWithSeveralTagsIsTheFirstKind() throws {
        let tags = [("name", "Mill"), ("tourism", "museum"), ("amenity", "cafe"), ("office", "yes")]
        let writer = try PBFWriter(to: path())
        writer.nodes([
            PBFNode(id: 1, lat: 1, lon: 2, tags: tags), PBFNode(id: 2, lat: 1, lon: 2, tags: [("name", "Nameless")]),
            PBFNode(id: 3, lat: 1, lon: 2, tags: [("shop", "bakery")])
        ])
        writer.ways([PBFWay(id: 5, refs: [1, 2, 3, 1], tags: tags)])
        try writer.finish()
        var nodes = VenueNodes(), shapes = VenueShapes()
        try PBFReader(url: path()).read(into: &nodes)
        try PBFReader(url: path()).read(into: &shapes)
        XCTAssertEqual(nodes.venues.map(\.venue.tag), ["amenity=cafe", "shop=bakery"])
        XCTAssertEqual(nodes.venues.map(\.venue.others), [["tourism=museum", "office=yes"], []])
        XCTAssertEqual(nodes.venues.map(\.venue.names.own), ["Mill", ""])
        XCTAssertEqual(shapes.venues.map(\.tag), ["amenity=cafe"])
        XCTAssertEqual(shapes.venues.map(\.names.own), ["Mill"])
    }

    /// As the rules have them.
    func testTheKindsWithAnotherIconBesideAKeyAreThoseOfTheRules() throws {
        let hideable = HideableGenerator.categories.map(\.key).filter { $0 != "internet_access" }
        let kinds = "(amenity|shop|tourism|office|healthcare)=[a-z_]+"
        let pattern = try Regex("^(\(kinds)) & (\(hideable.joined(separator: "|")))=\\* *\\[0x")
        var refined: [String: Set<String>] = [:]
        for rule in try pointRules() {
            if let found = rule.firstMatch(of: pattern)?.output {
                refined[String(found[1].substring ?? ""), default: []].insert(String(found[3].substring ?? ""))
            }
        }
        // Not the diesel for lorries, with the icon of any fuel, and the springs of 1 site.
        let known = Set(
            hideable + [
                "amenity", "shop", "tourism", "office", "healthcare", "name", "brand", "operator", "ref", "access",
                "fuel:HGV_diesel", "source_ref"
            ]
        )
        let kind = try Regex(kinds), key = try Regex("([a-zA-Z_:]+) *(!?=|!?~)")
        for rule in try pointRules() {
            let condition = rule.prefix { $0 != "{" && $0 != "[" }
            let keys = condition.matches(of: key).compactMap { $0.output[1].substring.map(String.init) }.filter {
                !known.contains($0) && !$0.hasPrefix("mkgmap:") && !$0.hasPrefix("kmap:")
            }
            for found in condition.matches(of: kind) where !keys.isEmpty {
                refined[String(found.output[0].substring ?? ""), default: []].formUnion(keys)
            }
        }
        XCTAssertEqual(refined.removeValue(forKey: "amenity=fast_food"), ["cuisine"], "a label for want of a name")
        XCTAssertEqual(refined.removeValue(forKey: "amenity=restaurant"), ["cuisine"], "that of any kind")
        XCTAssertEqual(refined, VenueReader.refined.mapValues { [$0] })
    }

    /// The rules end with the icon of such a kind, or take the cuisine off, or name it.
    func testTheKindsWithoutTheIconOfTheirCuisineAreThoseOfTheRules() throws {
        let rules = try pointRules()
        for kind in VenueReader.unrefinedByCuisine {
            let own = rules.filter { $0.prefix { $0 != "{" && $0 != "[" }.trimmingCharacters(in: .whitespaces) == kind }
            XCTAssertTrue(own.contains { !$0.contains("continue") || $0.contains("delete cuisine") }, kind)
        }
        XCTAssertTrue(rules.contains { $0.hasPrefix("amenity=bar ") && $0.contains("continue]") }, "it goes on")
        for (kind, isShown) in [("bar", true), ("cafe", false)] {
            let found = try read([[("amenity", kind), ("cuisine", "burger"), ("name", "A")]])
            XCTAssertEqual(found.first?.details, isShown ? ["cuisine=burger"] : [])
        }
    }

    func testEveryKindThatCanBeHiddenIsKnown() {
        let unknown = HideableGenerator.categories.map(\.key).filter { key in
            Array(key.utf8).withUnsafeBytes { VenueReader.words.kind(of: $0) == nil }
        }
        XCTAssertEqual(unknown, [])
    }

    /// A rule with a condition on another key too is of that one.
    func testTheTagsWithAPointOfTheirOwnAreThoseOfTheRules() throws {
        let tag = try Regex("([a-zA-Z0-9_:]+)=([a-z0-9_]+)")
        var found: Set<String> = []
        for rule in try pointRules() where rule.contains("[0x") {
            let condition = rule.prefix { $0 != "{" && $0 != "[" }
            let isOfAnother = condition.split(separator: "&").contains { part in
                guard let only = part.trimmingCharacters(in: .whitespaces).wholeMatch(of: tag) else { return false }
                return HideableGenerator.categories.map(\.key).contains(String(only.output[1].substring ?? ""))
            }
            guard !isOfAnother else { continue }
            for tag in condition.matches(of: tag) { found.insert(String(tag.output[0].substring ?? "")) }
        }
        let kinds = ["amenity", "shop", "tourism", "office", "healthcare"]
        let others = found.subtracting(HideableFeatures.tags).filter { tag in
            !kinds.contains(String(tag.prefix { $0 != "=" })) && !tag.contains(":")
        }
        XCTAssertEqual(others.sorted(), VenueReader.unhideable.sorted())
    }

    func testAKeyOfNoIsNoKind() throws {
        let writer = try PBFWriter(to: path())
        let tags = [("amenity", "no"), ("shop", "bakery"), ("name", "no")]
        writer.nodes([
            PBFNode(id: 1, lat: 1, lon: 2, tags: tags), PBFNode(id: 2, lat: 1, lon: 2, tags: [("shop", "no")]),
            PBFNode(id: 3, lat: 1, lon: 2, tags: [("no", "yes")])
        ])
        try writer.finish()
        var nodes = VenueNodes()
        try PBFReader(url: path()).read(into: &nodes)
        XCTAssertEqual(nodes.venues.map(\.venue.tag), ["shop=bakery"])
        XCTAssertEqual(nodes.venues.map(\.venue.names.own), ["no"])
    }

    /// An empty name is none, and of a key with 2 values the last one counts.
    func testOddTagsHaveAFixedReading() throws {
        let writer = try PBFWriter(to: path())
        let tags = [("name", "Mill"), ("amenity", "bar"), ("shop", "bakery"), ("amenity", "cafe"), ("name", "")]
        writer.nodes([PBFNode(id: 1, lat: 1, lon: 2, tags: tags)])
        writer.ways([PBFWay(id: 5, refs: [1, 2, 3, 1], tags: tags)])
        try writer.finish()
        var nodes = VenueNodes(), shapes = VenueShapes()
        try PBFReader(url: path()).read(into: &nodes)
        try PBFReader(url: path()).read(into: &shapes)
        XCTAssertEqual(nodes.venues.map(\.venue.tag), ["amenity=cafe"])
        XCTAssertEqual(nodes.venues.map(\.venue.names.own), [""])
        XCTAssertEqual(shapes.venues.map(\.tag), ["amenity=cafe"])
        XCTAssertEqual(shapes.venues.map(\.names.own), [""])
    }

    /// The rules draw both as the first of them.
    func testTheHealthcareOfAHospitalIsNoKindOfItsOwn() throws {
        let kinds = try read([
            [("healthcare", "hospital"), ("amenity", "hospital")], [("amenity", "cafe"), ("healthcare", "laboratory")],
            [("healthcare", "laboratory")]
        ])
        XCTAssertEqual(kinds.map(\.tag), ["amenity=hospital", "amenity=cafe", "healthcare=laboratory"])
        XCTAssertEqual(kinds.map(\.others), [[], ["healthcare=laboratory"], []])
    }

    func testTheOtherKindsAreInOrderAndOnce() throws {
        let venue = try read([
            [
                ("office", "yes"), ("shop", "bakery"), ("amenity", "cafe"), ("tourism", "museum"), ("shop", "kiosk")
            ]
        ])
        XCTAssertEqual(venue.first?.others, ["shop=kiosk", "tourism=museum", "office=yes"])
        XCTAssertEqual(venue.first?.without(["amenity=cafe"])?.tag, "shop=kiosk")
    }

    func testTheLabelAndTheAccessAreRead() throws {
        let bank = ("amenity", "bank")
        let venues = try read([
            [bank, ("ref", "7"), ("operator", "Zop"), ("brand", "Bim")], [bank, ("ref", "7"), ("operator", "Zop")],
            [bank, ("ref", "7")], [bank, ("access", "private"), ("description", "Old")], [bank, ("access", "no")],
            [bank, ("access", "customers")], [bank, ("access", "permit")], [bank, ("access", "yes")]
        ])
        XCTAssertEqual(venues.map(\.firm), ["Zop", "Zop", "", "", "", "", "", ""])
        XCTAssertEqual(venues.prefix(2).map(\.brand), ["Bim", ""])
        XCTAssertEqual(venues.prefix(4).map(\.ref), ["7", "7", "7", ""])
        XCTAssertEqual(venues.map(\.access), [.open, .open, .open, .closed, .closed, .customers, .permit, .open])
        XCTAssertEqual(venues.flatMap(\.descriptions), ["Old"])
    }
}

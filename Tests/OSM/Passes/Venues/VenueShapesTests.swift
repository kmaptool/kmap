import XCTest

@testable import kmap

final class VenueShapesTests: PBFTestCase {
    private let school = [("amenity", "school")]

    /// By it the blocks with the ways of multipolygons are found again.
    func testTheRangeIsOfAllTheWaysOfABlock() throws {
        try written(to: path()) { writer in
            writer.ways([
                PBFWay(id: 7, refs: [1, 2], tags: []), PBFWay(id: 3, refs: [1, 2, 3, 1], tags: school),
                PBFWay(id: 9, refs: [1, 2], tags: [])
            ])
        }
        var shapes = VenueShapes()
        try PBFReader(url: path()).read(into: &shapes)
        XCTAssertEqual(shapes.wayIDs, 3...9)
    }

    /// Of a repeated area the map has the last copy.
    func testOnlyTheLastCopyOfAnAreaIsOne() throws {
        let shop = [("shop", "books")]
        try written(to: path()) { writer in
            writer.ways([
                PBFWay(id: 1, refs: [1, 2, 3, 1], tags: school), PBFWay(id: 1, refs: [1, 2, 3, 1], tags: shop)
            ])
            writer.relations(
                [school, shop].map {
                    PBFRelation(
                        id: 5,
                        members: [.init(kind: 1, ref: 9, role: "outer")],
                        tags: [("type", "multipolygon")] + $0
                    )
                }
            )
        }
        var shapes = VenueShapes()
        try PBFReader(url: path()).read(into: &shapes)
        let corners: [Int64: (x: Double, y: Double)] = [1: (0, 0), 2: (1, 0), 3: (1, 1)]
        let areas = shapes.areas([[[1, 2, 3, 1]], [[1, 2, 3, 1]]]) { corners[$0] }
        XCTAssertEqual(areas.map(\.id), [.way(1), .relation(5)])
        XCTAssertEqual(areas.map(\.venue.tag), ["shop=books", "shop=books"])
    }

    /// The tags of a multipolygon without a ring stay on its ways.
    func testAMultipolygonWithoutRingsTakesNoWay() throws {
        try written(to: path()) { writer in
            writer.ways([PBFWay(id: 1, refs: [1, 2, 3, 1], tags: school)])
            writer.relations([
                PBFRelation(
                    id: 5,
                    members: [.init(kind: 1, ref: 1, role: "outer")],
                    tags: [("type", "multipolygon")] + school
                )
            ])
        }
        var shapes = VenueShapes()
        try PBFReader(url: path()).read(into: &shapes)
        let corners: [Int64: (x: Double, y: Double)] = [1: (0, 0), 2: (1, 0), 3: (1, 1)]
        XCTAssertEqual(shapes.areas([[]]) { corners[$0] }.map(\.id), [.way(1)])
        XCTAssertEqual(shapes.areas([[[1, 2, 3, 1]]]) { corners[$0] }.map(\.id), [.relation(5)])
    }

    /// The way keeps the tags that the multipolygon does not have.
    func testAnOuterWayKeepsAVenueOfItsOwn() throws {
        let shop = ("shop", "books"), office = ("office", "yes")
        XCTAssertEqual(try tags(ofWay: school + [shop], in: school), ["shop=books", "amenity=school"])
        XCTAssertEqual(try tags(ofWay: school + [shop, office], in: school + [shop]), ["office=yes", "amenity=school"])
        XCTAssertEqual(try tags(ofWay: school + [shop], in: school + [shop]), ["amenity=school"])
    }

    /// Only the relation is drawn as a park.
    func testAnOuterWayLosesTheOtherKindsOfItsMultipolygon() throws {
        let park = ("leisure", "park"), shop = ("shop", "books")
        let areas = try areas(ofWay: [shop, park], in: school + [park])
        XCTAssertEqual(areas.map(\.venue.tag), ["shop=books", "amenity=school"])
        XCTAssertEqual(areas.map(\.venue.features), [[], ["leisure=park"]])
    }

    /// And their details, as the Wi-Fi.
    func testAnOuterWayLosesTheDetailsOfItsMultipolygon() throws {
        let internet = ("internet_access", "wlan"), shop = ("shop", "books")
        let areas = try areas(ofWay: [shop, internet], in: school + [internet])
        XCTAssertEqual(areas.map(\.venue.details), [[], ["internet_access=wlan"]])
    }

    /// A sink is used again for another block.
    func testAContactStaysWithItsAreaOverTheBlocks() throws {
        var part = VenueShapes(), all = VenueShapes()
        for id in [1, 2] as [Int64] {
            try written(to: path()) { writer in
                writer.ways([PBFWay(id: id, refs: [1, 2, 3, 1], tags: school + [("phone", "\(id)")])])
            }
            part.clear()
            try PBFReader(url: path()).read(into: &part)
            all.absorb(part)
        }
        let corners: [Int64: (x: Double, y: Double)] = [1: (0, 0), 2: (1, 0), 3: (1, 1)]
        let areas = all.areas([]) { corners[$0] }
        XCTAssertEqual(areas.map(\.id), [.way(1), .way(2)])
        XCTAssertEqual(areas.map(\.contact.tags.first?.1), ["1", "2"])
    }

    private func tags(ofWay way: [(String, String)], in multipolygon: [(String, String)]) throws -> [String] {
        try areas(ofWay: way, in: multipolygon).map(\.venue.tag)
    }

    /// Those of a way and of a multipolygon that it is the outer ring of.
    private func areas(ofWay way: [(String, String)], in multipolygon: [(String, String)]) throws -> [VenueArea] {
        try written(to: path()) { writer in
            writer.ways([PBFWay(id: 1, refs: [1, 2, 3, 1], tags: way)])
            writer.relations([
                PBFRelation(
                    id: 5,
                    members: [.init(kind: 1, ref: 1, role: "outer")],
                    tags: [("type", "multipolygon")] + multipolygon
                )
            ])
        }
        var shapes = VenueShapes()
        try PBFReader(url: path()).read(into: &shapes)
        let corners: [Int64: (x: Double, y: Double)] = [1: (0, 0), 2: (1, 0), 3: (1, 1)]
        return shapes.areas([[[1, 2, 3, 1]]]) { corners[$0] }
    }
}

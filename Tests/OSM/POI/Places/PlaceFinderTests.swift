import XCTest

@testable import kmap

final class PlaceFinderTests: PBFTestCase {
    /// 2 extracts of different days have a way in 2 versions.
    func testAWayOfTwoExtractsIsThatOfTheFirst() throws {
        let rules = PlaceRules(language: "en", nameOrder: ["name"], codePage: CodePage.utf8, hidden: HiddenTags([]))
        let tags = [
            ("type", "multipolygon"), ("tourism", "museum"), ("name", "Mill"),
            ("description", "A mill of 1830, open daily")
        ]
        var urls: [URL] = [], blocks: [WayBlocks] = [], found = GPIScan(rules: rules)
        for (name, south, first) in [("a", 44.0, Int64(1)), ("b", 45, 11)] {
            let url = path(name)
            try written(to: url) { writer in
                let corners = [(0.0, 0.0), (0, 0.02), (0.02, 0.02), (0.02, 0)]
                writer.nodes(
                    corners.enumerated().map {
                        PBFNode(id: first + Int64($0), lat: south + $1.0, lon: 33 + $1.1, tags: [])
                    }
                )
                writer.ways([PBFWay(id: 10, refs: [0, 1, 2, 3, 0].map { first + $0 }, tags: [])])
                guard name == "a" else { return }
                writer.relations([
                    PBFRelation(id: 100, members: [.init(kind: 1, ref: 10, role: "outer")], tags: tags)
                ])
            }
            var own = WayBlocks()
            try PBFReader(url: url).readNumbered(make: { GPIScan(rules: rules) }) { part, blob in
                own.add(part.wayIDs, of: blob)
                found.absorb(part)
                part.clear()
            }
            urls.append(url)
            blocks.append(own)
        }
        let places = try PlaceFinder(scan: found, urls: urls, wayBlocks: blocks, shouldStop: { false }).places()
        XCTAssertEqual(places.map(\.lat).map { ($0 * 100).rounded() / 100 }, [44.01])
    }

    private let view = [("tourism", "museum"), ("name", "Mill"), ("description", "A mill of 1830, open daily")]

    private func places(
        _ nodes: [(Double, Double)],
        _ ways: [PBFWay],
        _ relations: [PBFRelation] = []
    ) throws -> [DescribedPlace] {
        let rules = PlaceRules(language: "en", nameOrder: ["name"], codePage: CodePage.utf8, hidden: HiddenTags([]))
        try written(to: path()) { writer in
            writer.nodes(nodes.enumerated().map { PBFNode(id: Int64($0), lat: 44 + $1.0, lon: 33 + $1.1, tags: []) })
            writer.ways(ways)
            writer.relations(relations)
        }
        var found = GPIScan(rules: rules), blocks = WayBlocks()
        try PBFReader(url: path()).readNumbered(make: { GPIScan(rules: rules) }) { part, blob in
            blocks.add(part.wayIDs, of: blob)
            found.absorb(part)
            part.clear()
        }
        return try PlaceFinder(scan: found, urls: [path()], wayBlocks: [blocks], shouldStop: { false }).places()
    }

    /// The small ring has more nodes.
    func testThePointIsInTheRingWithTheMostGround() throws {
        let places = try places(
            [(0, 0), (0, 0.1), (0.1, 0.1), (0.1, 0), (1, 1), (1, 1.01), (1.005, 1.02), (1.01, 1.01), (1.01, 1)],
            [PBFWay(id: 1, refs: [0, 1, 2, 3, 0], tags: []), PBFWay(id: 2, refs: [4, 5, 6, 7, 8, 4], tags: [])],
            [
                PBFRelation(
                    id: 9,
                    members: [1, 2].map { .init(kind: 1, ref: $0, role: "outer") },
                    tags: [("type", "multipolygon")] + view
                )
            ]
        )
        XCTAssertEqual(places.map { ($0.lat * 100).rounded() / 100 }, [44.05])
    }

    func testAnOuterWayWithATextOfItsOwnHasItsPoint() throws {
        let ground = [(0.0, 0.0), (0, 0.1), (0.1, 0.1), (0.1, 0)]
        for (own, count) in [
            (view, 1), ([("tourism", "museum"), ("description", "The old barn, closed since 1990")], 2)
        ] {
            let places = try places(
                ground,
                [PBFWay(id: 1, refs: [0, 1, 2, 3, 0], tags: own)],
                [
                    PBFRelation(
                        id: 9,
                        members: [.init(kind: 1, ref: 1, role: "outer")],
                        tags: [("type", "multipolygon")] + view
                    )
                ]
            )
            XCTAssertEqual(places.count, count)
        }
    }

    /// 1 way around the ground and the yard, which touch in a node.
    func testThePointIsNotInAYardThatTouchesTheOuterRing() throws {
        let places = try places(
            [(0, 0), (0, 0.1), (0.1, 0.1), (0.1, 0), (0.02, 0.08), (0.08, 0.08), (0.08, 0.02)],
            [PBFWay(id: 1, refs: [0, 1, 2, 3, 0, 4, 5, 6, 0], tags: view)]
        )
        let place = try XCTUnwrap(places.first)
        XCTAssertEqual(place.lat, 44.05, accuracy: 0.001)
        XCTAssertTrue(place.lon > 33.08 || place.lon < 33.0125, "\(place.lon)")
    }

    /// Its halves run opposite ways, and their areas would cancel out.
    func testThePointOfAnEightIsInItsLargerHalf() throws {
        let places = try places(
            [(0, 0), (0.1, 0.1), (0.1, -0.1), (-0.08, 0.08), (-0.08, -0.08)],
            [PBFWay(id: 1, refs: [0, 1, 2, 0, 3, 4, 0], tags: view)]
        )
        XCTAssertEqual(places.map(\.lat).map { ($0 * 100).rounded() / 100 }, [44.07])
    }
}

import XCTest

@testable import kmap

final class VenueMarksTests: XCTestCase {
    private func area(
        _ id: Int64,
        _ box: (Double, Double, Double, Double),
        tag: String = "amenity=cafe",
        others: [String] = [],
        name: String = "",
        seen: Int = 0
    ) -> VenueArea {
        let ring: [(x: Double, y: Double)] = [
            (box.0, box.1), (box.2, box.1),
            (box.2, box.3), (box.0, box.3), (box.0, box.1)
        ]
        return VenueArea(id: .way(id), seen: seen, venue: Venue(tag: tag, others: others, name: name), rings: [ring])!
    }

    private func marked(_ areas: [VenueArea], nodes: [VenueNode] = []) -> Set<Int64> {
        VenueMarks(areas: areas, nodes: nodes).keepers().repeated.ways
    }

    func testANestedPlaceNamedOtherwiseKeepsItsPoint() {
        let campus = area(1, (0, 0, 10, 10), tag: "amenity=hospital", name: "City Hospital")
        let wing = area(2, (2, 2, 4, 4), tag: "amenity=hospital", name: "Children's Hospital", seen: 1)
        XCTAssertTrue(marked([campus, wing]).isEmpty)
        let same = area(3, (2, 2, 4, 4), tag: "amenity=hospital", name: "City Hospital", seen: 2)
        XCTAssertEqual(marked([campus, same]), [3])
        XCTAssertTrue(
            marked(
                [campus],
                nodes: [VenueNode(id: 1, venue: Venue(tag: "amenity=hospital", name: "Clinic"), x: 5, y: 5)]
            )
            .isEmpty
        )
        // Marked for an unnamed node, the campus would lose its name.
        XCTAssertTrue(
            marked([campus], nodes: [VenueNode(id: 1, venue: Venue(tag: "amenity=hospital", name: ""), x: 5, y: 5)])
                .isEmpty
        )
    }

    func testTheInnerOfTwoAreasSayingTheSameThingIsMarked() {
        let marked = self.marked(
            [
                area(1, (0, 0, 10, 10), name: "Named"),
                area(2, (2, 2, 4, 4), seen: 1)
            ]
        )
        XCTAssertEqual(marked, [2])
    }

    func testTheNamedOneSurvivesWhereTheNamingRunsTheOtherWay() {
        let marked = self.marked(
            [
                area(1, (0, 0, 10, 10)),
                area(2, (2, 2, 4, 4), name: "Named", seen: 1)
            ]
        )
        XCTAssertEqual(marked, [1])
    }

    func testAreasSayingDifferentThingsAreBothKept() {
        let marked = self.marked(
            [
                area(1, (0, 0, 10, 10), tag: "amenity=cafe"),
                area(2, (2, 2, 4, 4), tag: "shop=bakery", seen: 1)
            ]
        )
        XCTAssertTrue(marked.isEmpty)
    }

    /// Its shop would be on no map.
    func testAnAreaGoesOnlyForAPlaceWithAllItsTags() {
        let shop = ["shop=bakery"], whole = (0.0, 0.0, 10.0, 10.0), part = (2.0, 2.0, 4.0, 4.0)
        XCTAssertEqual(marked([area(1, whole), area(2, part, others: shop, seen: 1)]), [])
        XCTAssertEqual(marked([area(1, whole, others: shop), area(2, part, others: shop, seen: 1)]), [2])
        // One has the shop, and the other the name.
        XCTAssertEqual(marked([area(1, whole, others: shop), area(2, part, name: "Zop", seen: 1)]), [])
        for (others, gone) in [([], []), (shop, [1])] as [([String], [Int64])] {
            let node = VenueNode(id: 1, venue: Venue(tag: "amenity=cafe", others: others, name: ""), x: 5, y: 5)
            XCTAssertEqual(marked([area(1, whole, others: shop)], nodes: [node]), Set(gone))
        }
    }

    /// The map draws 1 of the kinds, which may be the other one.
    func testAnAreaDoesNotGoForAPlaceWithAKindMore() {
        let whole = (0.0, 0.0, 10.0, 10.0), part = (2.0, 2.0, 4.0, 4.0), shop = "shop=bakery"
        let both = area(1, whole, others: [shop]), node = VenueNode(id: 1, venue: both.venue, x: 5, y: 5)
        for tag in ["amenity=cafe", shop] {
            XCTAssertEqual(marked([both, area(2, part, tag: tag, seen: 1)]), [], tag)
            XCTAssertEqual(marked([area(2, whole, tag: tag)], nodes: [node]), [], tag)
        }
        XCTAssertEqual(marked([area(2, whole, others: [shop])], nodes: [node]), [2])
    }

    func testAMedicalAreaGoesForAPlaceWithBothTags() {
        let both = Venue(tag: "amenity=clinic", healthcare: "healthcare=clinic", names: VenueNames(own: "A"))
        let clinic = area(1, (0, 0, 10, 10), tag: "healthcare=clinic", name: "A")
        XCTAssertEqual(marked([clinic], nodes: [VenueNode(id: 1, venue: both, x: 5, y: 5)]), [1])
    }

    /// Of parkings, by the rules of the map. A private one is on no map.
    func testAParkingGoesOnlyForOneWithTheSameAccess() {
        func marked(_ tag: String, _ outer: VenueAccess, _ inner: VenueAccess) -> Set<Int64> {
            let ring: [(x: Double, y: Double)] = [(0, 0), (9, 0), (9, 9), (0, 9), (0, 0)]
            let areas = [(outer, 1.0), (inner, 0.5)].enumerated().map { at, area in
                VenueArea(
                    id: .way(Int64(at) + 1),
                    seen: at,
                    venue: Venue(tag: tag, name: "", access: area.0),
                    rings: [ring.map { ($0.x * area.1, $0.y * area.1) }]
                )!
            }
            return VenueMarks(areas: areas, nodes: []).keepers().repeated.ways
        }
        XCTAssertEqual(marked("amenity=parking", .closed, .open), [])
        XCTAssertEqual(marked("amenity=parking", .customers, .open), [])
        XCTAssertEqual(marked("amenity=parking", .customers, .customers), [2])
        XCTAssertEqual(marked("amenity=school", .closed, .open), [2])
    }

    func testTwoAreasSideBySideAreBothKept() {
        let marked = self.marked(
            [
                area(1, (0, 0, 4, 4)),
                area(2, (6, 6, 10, 10), seen: 1)
            ]
        )
        XCTAssertTrue(marked.isEmpty)
    }

    func testAnAreaOverlappingWithoutEnclosingIsKept() {
        let marked = self.marked(
            [
                area(1, (0, 0, 10, 10)),
                area(2, (8, 8, 14, 14), seen: 1)
            ]
        )
        XCTAssertTrue(marked.isEmpty)
    }

    func testAnAreaDrawnRoundAPOINodeThatAlreadySaysSoIsMarked() {
        let marked = self.marked(
            [area(1, (0, 0, 10, 10))],
            nodes: [VenueNode(id: 1, venue: Venue(tag: "amenity=cafe", name: ""), x: 5, y: 5)]
        )
        XCTAssertEqual(marked, [1])
    }

    /// Otherwise the name would be lost.
    func testANamedAreaIsKeptOverAnUnnamedNodeInsideIt() {
        XCTAssertTrue(
            marked(
                [area(1, (0, 0, 10, 10), tag: "amenity=post_office", name: "Почта")],
                nodes: [VenueNode(id: 1, venue: Venue(tag: "amenity=post_office", name: ""), x: 5, y: 5)]
            ).isEmpty
        )
        XCTAssertEqual(
            marked(
                [area(1, (0, 0, 10, 10), tag: "amenity=post_office", name: "Почта")],
                nodes: [VenueNode(id: 1, venue: Venue(tag: "amenity=post_office", name: "Почта"), x: 5, y: 5)]
            ),
            [1],
            "the node says the same, name and all"
        )
    }

    func testANodeOutsideTheAreaOrSayingSomethingElseChangesNothing() {
        XCTAssertTrue(
            marked(
                [area(1, (0, 0, 10, 10))],
                nodes: [VenueNode(id: 1, venue: Venue(tag: "amenity=cafe", name: ""), x: 50, y: 50)]
            ).isEmpty
        )
        XCTAssertTrue(
            marked(
                [area(1, (0, 0, 10, 10))],
                nodes: [VenueNode(id: 1, venue: Venue(tag: "shop=bakery", name: ""), x: 5, y: 5)]
            ).isEmpty
        )
    }

    func testThreeNestedAreasLeaveOnlyTheOutermost() {
        let marked = self.marked(
            [
                area(1, (0, 0, 10, 10)),
                area(2, (2, 2, 8, 8), seen: 1),
                area(3, (3, 3, 5, 5), seen: 2)
            ]
        )
        XCTAssertEqual(marked, [2, 3])
    }

    func testTwoAreasOfTheSameSizeAreOrderedByWhereTheyStoodInTheFile() {
        // The sort is not stable.
        for _ in 0..<5 {
            XCTAssertEqual(marked([area(1, (0, 0, 10, 10), seen: 0), area(2, (0, 0, 10, 10), seen: 1)]), [2])
        }
    }

    /// By the size, however many areas the grid has.
    func testAnAreaGoesForTheSmallestAroundIt() {
        let nested = [
            area(1, (0, 0, 10, 10), name: "Outer"), area(2, (2, 2, 8, 8), name: "Near", seen: 1),
            area(3, (4, 4, 5, 5), seen: 2)
        ]
        for others in [0, VenueGrid.leastWorthIndexing] {
            let far = (0..<others).map { (at: Int) -> VenueArea in
                let west = Double(at) + 20
                return area(Int64(at) + 10, (west, 0, west + 0.1, 0.1), name: "N\(at)", seen: at + 3)
            }
            let gone = VenueMarks(areas: nested + far, nodes: []).keepers().areas
            let expected: [VenueID: RepeatedVenue] = [
                .way(3): RepeatedVenue(around: .way(2), contact: VenueContact())
            ]
            XCTAssertEqual(gone, expected)
        }
    }

    func testAnAreaGoesForAllPlacesOnIt() {
        let nodes = [1, 2].map { (id: Int64) -> VenueNode in
            VenueNode(id: id, venue: Venue(tag: "amenity=cafe", name: "C\(id)"), x: 5, y: 5)
        }
        let areas = [area(1, (0, 0, 10, 10)), area(2, (1, 1, 2, 2), name: "Inner", seen: 1)]
        let gone = VenueMarks(areas: areas, nodes: nodes).keepers().areas
        let expected: [VenueID: Set<VenueKeeper>] = [.way(1): [.node(1), .node(2), .area(.way(2))]]
        XCTAssertEqual(gone.mapValues(\.within), expected)
    }

    /// The 2nd is in the 1st, and has a smaller copy of it in itself.
    func testAnAreaTwiceInAFileIsNotLost() {
        let areas = [area(1, (0, 0, 9, 9)), area(2, (2, 2, 6, 6), seen: 1), area(1, (3, 3, 4, 4), seen: 2)]
        XCTAssertEqual(marked(areas), [2])
    }

    /// The reference, without an index.
    private func markBySweeping(_ areas: [VenueArea], nodes: [VenueNode] = []) -> Set<Int64> {
        var marked = Set<VenueID>()
        for area in areas
        where nodes.contains(where: {
            $0.venue.tag == area.venue.tag && !(area.venue.names.own != "" && $0.venue.names.own == "")
                && area.contains(($0.x, $0.y))
        }) {
            marked.insert(area.id)
        }
        for group in Dictionary(grouping: areas, by: \.venue.tag).values {
            let group = group.sorted { $0.size == $1.size ? $0.seen < $1.seen : $0.size > $1.size }
            for (i, outer) in group.enumerated() {
                for inner in group[(i + 1)...] where outer.encloses(inner) {
                    marked.insert(inner.venue.names.own != "" && outer.venue.names.own == "" ? outer.id : inner.id)
                }
            }
        }
        return RepeatedVenues(marked).ways
    }

    /// As in an extract: mostly small areas, a few large, in clusters.
    private func scatter(
        _ count: Int,
        seed: UInt64,
        tags: [String] = ["amenity=cafe", "shop=bakery"]
    ) -> (areas: [VenueArea], nodes: [VenueNode]) {
        var state = seed
        func next() -> Double {  // xorshift, so the case is repeatable
            state ^= state << 13; state ^= state >> 7; state ^= state << 17
            return Double(state % 1_000_000) / 1_000_000
        }
        var areas: [VenueArea] = []
        var nodes: [VenueNode] = []
        let towns = (0..<6).map { _ in (next() * 40, next() * 30) }
        for i in 0..<count {
            let town = towns[Int(next() * Double(towns.count)) % towns.count]
            let x = town.0 + next() * 0.2, y = town.1 + next() * 0.2
            // About 1 in 12 is large enough to enclose others.
            let size = next() < 0.08 ? next() * 0.15 + 0.02 : next() * 0.004 + 0.0002
            let tag = tags[i % tags.count]
            areas.append(
                area(
                    Int64(i + 1),
                    (x, y, x + size, y + size),
                    tag: tag,
                    name: next() < 0.4 ? "Named" : "",
                    seen: i
                )
            )
            if next() < 0.3 {
                nodes.append(VenueNode(id: 1, venue: Venue(tag: tag, name: ""), x: x + size / 2, y: y + size / 2))
            }
        }
        return (areas, nodes)
    }

    func testTheIndexedAnswerIsTheSweptAnswer() {
        for seed in [1, 7, 99, 4242] as [UInt64] {
            let (areas, nodes) = scatter(400, seed: seed)
            XCTAssertEqual(
                marked(areas, nodes: nodes),
                markBySweeping(areas, nodes: nodes),
                "seed \(seed)"
            )
        }
    }

    func testTheIndexedAnswerHoldsWhereTheGroupIsBigEnoughToIndex() {
        // A smaller group has no grid.
        for count in [
            VenueGrid.leastWorthIndexing - 1,
            VenueGrid.leastWorthIndexing,
            VenueGrid.leastWorthIndexing + 1, 900
        ] {
            let (areas, nodes) = scatter(count, seed: 31)
            XCTAssertEqual(
                marked(areas, nodes: nodes),
                markBySweeping(areas, nodes: nodes),
                "\(count) area(s)"
            )
        }
    }

    func testAreasOfOneSizeAndOnePlaceStillAgree() {
        // The grid has 1 level and 1 cell.
        var areas: [VenueArea] = []
        for i in 0..<200 { areas.append(area(Int64(i + 1), (5, 5, 6, 6), seen: i)) }
        XCTAssertEqual(marked(areas), markBySweeping(areas))
    }

    func testABoxWithNoWidthDoesNotUpsetTheIndex() {
        var areas: [VenueArea] = []
        for i in 0..<100 {
            areas.append(area(Int64(i + 1), (0, Double(i), 10, Double(i)), seen: i))
        }
        areas.append(area(999, (0, 0, 10, 100), name: "Named", seen: 100))
        XCTAssertEqual(marked(areas), markBySweeping(areas))
    }

    func testTwoAreasAContinentApartAgree() {
        // The span needs more levels than the grid has.
        var areas: [VenueArea] = []
        for i in 0..<80 {
            let x = Double(i) * 4
            areas.append(area(Int64(i + 1), (x, 0, x + 0.0001, 0.0001), seen: i))
        }
        areas.append(area(500, (-10, -10, 320, 320), name: "Named", seen: 80))
        let nodes = [VenueNode(id: 1, venue: Venue(tag: "amenity=cafe", name: ""), x: 4.00005, y: 0.00005)]
        XCTAssertEqual(marked(areas, nodes: nodes), markBySweeping(areas, nodes: nodes))
    }

    func testEveryAreaCoveringAPointIsOffered() {
        let (areas, _) = scatter(500, seed: 5)
        var group = areas.filter { $0.venue.tag == "amenity=cafe" }
        group.sort { $0.size == $1.size ? $0.seen < $1.seen : $0.size > $1.size }
        let grid = VenueGrid(group)
        for probe in stride(from: 0.0, through: 40.0, by: 0.37) {
            for lift in [0.0, 3.1, 17.9, 29.3] {
                let point = (x: probe, y: lift)
                var offered = Set<Int>()
                grid.candidates(at: point) { offered.insert($0) }
                for (i, area) in group.enumerated()
                where point.x >= area.box.x0 && point.x <= area.box.x1
                    && point.y >= area.box.y0 && point.y <= area.box.y1
                {
                    XCTAssertTrue(
                        offered.contains(i),
                        "area \(area.id) covers \(point) and was not offered"
                    )
                }
            }
        }
    }

    /// Marked, it would lose its icon.
    func testOf2EqualAreasTheLaterOneGoes() {
        XCTAssertEqual(marked([area(1, (0, 0, 10, 10)), area(2, (0, 0, 10, 10), seen: 1)]), [2])
    }
}

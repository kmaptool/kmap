import XCTest

@testable import kmap

final class VenueKeepersTests: XCTestCase {
    private func keepers(_ goes: [(Int64, VenueKeeper)]) -> VenueKeepers {
        goes.reduce(into: VenueKeepers()) { $0.add(.way($1.0), going(for: $1.1)) }
    }

    private func going(for keeper: VenueKeeper, _ contact: VenueContact = VenueContact()) -> RepeatedVenue {
        if case .area(let id) = keeper { return RepeatedVenue(around: id, contact: contact) }
        return RepeatedVenue(within: [keeper], contact: contact)
    }

    private func way(_ id: Int64) -> VenueKeeper { .area(.way(id)) }

    func testTheAreasOfAllExtractsGo() {
        var all = keepers([(1, .node(1))])
        all.join(keepers([(2, way(3)), (1, .node(4))]))
        var both = keepers([(2, way(3))])
        both.add(.way(1), RepeatedVenue(within: [.node(1), .node(4)], contact: VenueContact()))
        XCTAssertEqual(all, both)
        XCTAssertEqual(all.repeated, RepeatedVenues([.way(1), .way(2)]))
    }

    /// Or none of them would be on the map.
    func testOfAreasThatGoForEachOther1Stays() {
        for (one, other, gone) in [
            ([(1, way(2))], [(2, way(1))], [1]), ([(1, way(2)), (2, way(3))], [(3, way(1))], [1, 2]),
            ([(1, way(2))], [(2, way(3)), (3, way(1))], [1, 2]), ([(1, way(2))], [(2, way(3))], [1, 2])
        ] as [([(Int64, VenueKeeper)], [(Int64, VenueKeeper)], [Int64])] {
            var all = keepers(one)
            all.join(keepers(other))
            XCTAssertEqual(all.repeated.ways, Set(gone))
        }
    }

    /// In 2 extracts another area is around it.
    func testTheAreaAroundOfTheFirstExtractCounts() {
        var all = keepers([(1, way(2))])
        all.join(keepers([(1, way(3))]))
        XCTAssertEqual(all.areas[.way(1)]?.around, .way(2))
    }

    /// Way 1 goes for way 2, which has a node of its own too.
    func testAPlaceThatGoesForAnAreaIsNoneForIt() {
        for back in [
            RepeatedVenue(within: [.node(9)], around: .way(1), contact: VenueContact()),
            RepeatedVenue(within: [.node(9), way(1)], contact: VenueContact())
        ] {
            var all = keepers([(1, way(2))])
            all.add(.way(2), back)
            XCTAssertEqual(all.areas[.way(2)], going(for: .node(9)))
        }
    }

    private func contact(_ number: String, _ phone: String = "") -> VenueContact {
        VenueContact([("addr:housenumber", number), ("phone", phone)].filter { !$0.1.isEmpty })
    }

    /// Way 1 goes for way 2, and that for the node.
    func testAContactGoesToThePlaceThatStays() {
        var all = VenueKeepers()
        all.add(.way(2), going(for: .node(7), contact("2")))
        all.add(.way(1), going(for: way(2), contact("1", "111")))
        all.add(.way(5), going(for: way(6)))
        XCTAssertEqual(all.contacts, [.node(7): [contact("1", "111"), contact("2")]], "by the ids")

        var others = VenueKeepers()
        others.add(.way(6), going(for: .node(8), contact("6")))
        all.join(others)
        XCTAssertEqual(all.contacts[.node(8)], [contact("6")])
    }

    func testAllPlacesOnTheGroundHaveItsAddress() {
        let places: Set<VenueKeeper> = [.node(1), .node(2), way(3)]
        var all = VenueKeepers()
        all.add(.way(9), RepeatedVenue(within: places, around: .way(8), contact: contact("9", "999")))
        XCTAssertEqual(all.contacts, Dictionary(uniqueKeysWithValues: places.map { ($0, [contact("9")]) }))

        // Way 3 goes for the one around it.
        all.add(.way(3), going(for: way(8)))
        XCTAssertEqual(Set(all.contacts.keys), [.node(1), .node(2)])
    }

    /// Which of the 2 places on way 2 it is of is not known.
    func testAnAddressWithinAnAreaOfSeveralPlacesIsOfNone() {
        var all = VenueKeepers()
        all.add(.way(2), RepeatedVenue(within: [.node(1), .node(2)], contact: VenueContact()))
        all.add(.way(1), going(for: way(2), contact("1")))
        XCTAssertEqual(all.contacts, [:])
    }

    func testAWayAndARelationOf1NumberAreApart() {
        var all = VenueKeepers()
        all.add(.relation(1), going(for: way(1)))
        var others = VenueKeepers()
        others.add(.way(1), going(for: .node(1)))
        all.join(others)
        XCTAssertEqual(all.repeated, RepeatedVenues([.way(1), .relation(1)]))
    }
}

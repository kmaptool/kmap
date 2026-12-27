import XCTest

@testable import kmap

final class VenueContactTests: XCTestCase {
    private func lacking(_ own: [(String, String)], _ others: [(String, String)]...) -> [String] {
        VenueContact(own).lacking(of: others.map { VenueContact($0) }).tags.map { "\($0.0)=\($0.1)" }
    }

    func testOnlyTheAddressAndThePhoneAreTaken() {
        let tags = [
            ("name", "A"), ("phone", "1"), ("addr:street", "S"), ("addr:housenumber", "5"), ("addr:flats", "1-9")
        ]
        XCTAssertEqual(lacking([], tags), ["addr:housenumber=5", "addr:street=S", "phone=1"])
        XCTAssertTrue(VenueContact([("amenity", "cafe")]).isEmpty)
        for key in ["street", "place", "city", "postcode", "housename", "housenumber"] {
            XCTAssertEqual(lacking([], [("addr:" + key, "1")]), ["addr:\(key)=1"])
        }
    }

    func testAnAddressIsFilledInOnlyWithItself() {
        let street = ("addr:street", "S"), number = ("addr:housenumber", "5")
        XCTAssertEqual(lacking([street], [street, number]), ["addr:housenumber=5"])
        XCTAssertEqual(lacking([("addr:city", "C")], [street, number]), ["addr:housenumber=5", "addr:street=S"])
        XCTAssertEqual(lacking([("addr:street", "Other")], [street, number]), [])
        XCTAssertEqual(lacking([street, number], [street, number]), [])
    }

    /// Whatever the order.
    func testOf2OtherAddressesNoneIsTaken() {
        let s1 = [("addr:street", "S"), ("addr:housenumber", "1")]
        let t2 = [("addr:street", "T"), ("addr:housenumber", "2")], city = [("addr:city", "C")]
        for others in [[s1, t2], [t2, s1]] {
            XCTAssertEqual(lacking([], others[0], others[1]), [])
            XCTAssertEqual(lacking([("addr:street", "S")], others[0], others[1]), ["addr:housenumber=1"])
        }
        XCTAssertEqual(lacking([], s1, city), ["addr:city=C", "addr:housenumber=1", "addr:street=S"])
    }

    /// The number is of the place, and not of the street.
    func testANumberInAPlaceIsNoneInAStreet() {
        let place = [("addr:place", "P"), ("addr:housenumber", "7")]
        XCTAssertEqual(lacking([("addr:street", "S")], place), [])
        XCTAssertEqual(lacking([], place, [("addr:street", "S")]), [])
        XCTAssertEqual(lacking([("addr:city", "C")], place), ["addr:housenumber=7", "addr:place=P"])
    }

    func testAPhoneIsAPhoneByEitherKey() {
        XCTAssertEqual(lacking([], [], [("phone", "3")], [("phone", "4")]), [], "none of 2")
        XCTAssertEqual(lacking([], [("phone", "3")], [], [("contact:phone", "3")]), ["phone=3"])
        XCTAssertEqual(lacking([], [("phone", "3"), ("phone", "4")]), ["phone=4"], "as in mkgmap")
        XCTAssertEqual(lacking([], [("contact:phone", "2")]), ["phone=2"])
        XCTAssertEqual(lacking([], [("contact:phone", "2"), ("phone", "1")]), ["phone=1"])
        XCTAssertEqual(lacking([("contact:phone", "2")], [("phone", "1")]), [])
        XCTAssertEqual(lacking([("addr:street", "Other")], [("addr:street", "S"), ("phone", "1")]), ["phone=1"])
    }
}

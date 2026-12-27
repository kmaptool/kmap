import XCTest

@testable import kmap

final class RingInteriorTests: XCTestCase {
    func testTheAreaIsTheSameEitherWayRound() {
        let ring: [(lat: Double, lon: Double)] = [(0, 0), (0, 4), (3, 4), (3, 0)]
        XCTAssertEqual(RingInterior.area(ring), 12)
        XCTAssertEqual(RingInterior.area(ring.reversed()), 12)
        XCTAssertEqual(RingInterior.area(ring + [(0, 0)]), 12, "closed")
        XCTAssertEqual(RingInterior.area([(0, 0), (1, 1)]), 0)
    }

    /// The centre of its box is in the bay.
    func testACrescentIsCarriedInsideItself() {
        let crescent: [(lat: Double, lon: Double)] = [
            (0, 0), (0, 10), (10, 10), (10, 0), (8, 0), (8, 8), (2, 8), (2, 0), (0, 0)
        ]
        let inside = RingInterior.point(crescent)!
        XCTAssertFalse(inside.lat > 2 && inside.lat < 8 && inside.lon < 8, "\(inside) is in the bay")
    }

    /// A U 20 m wide, far from 0. The centre of its box is in the yard.
    func testASmallHouseFarFromZeroIsCarriedInsideItself() throws {
        let metre = 1 / 111_320.0
        let shape: [(Double, Double)] = [(0, 0), (0, 20), (20, 20), (20, 15), (5, 15), (5, 5), (20, 5), (20, 0), (0, 0)]
        for at in 0..<50 {
            let origin = (lat: 60 + Double(at) * 0.0137, lon: 100 + Double(at) * 0.0171)
            let ring = shape.map { (lat: origin.lat + $0.0 * metre, lon: origin.lon + $0.1 * metre) }
            let point = try XCTUnwrap(RingInterior.point(ring))
            let north = (point.lat - origin.lat) / metre, east = (point.lon - origin.lon) / metre
            XCTAssertTrue((0...20).contains(north) && (0...20).contains(east), "\(north) \(east)")
            XCTAssertFalse(north > 5 && east > 5 && east < 15, "in the yard: \(north) \(east)")
        }
    }

    /// 10 m wide. The centre of its box is 1.7 m off.
    func testTheCentroidOfAHouse() throws {
        let metre = 1 / 111_320.0
        let point = try XCTUnwrap(RingInterior.point([(0, 0), (0, 10 * metre), (10 * metre, 0), (0, 0)]))
        XCTAssertEqual(point.lat / metre, 10.0 / 3, accuracy: 1e-6)
        XCTAssertEqual(point.lon / metre, 10.0 / 3, accuracy: 1e-6)
    }

    /// The hole is of another outer ring, so there is no ground between its sides and this one.
    func testAHoleOutsideTheRingIsNoGround() throws {
        let c: [(lat: Double, lon: Double)] = [
            (0, 0), (0, 10), (2, 10), (2, 1), (8, 1), (8, 10), (10, 10), (10, 0), (0, 0)
        ]
        let hole: [(lat: Double, lon: Double)] = [(3, 13), (3, 18), (7, 18), (7, 13), (3, 13)]
        let point = try XCTUnwrap(RingInterior.point(c, holes: [hole]))
        XCTAssertTrue((0...1).contains(point.lon), "\(point)")
        let own: [(lat: Double, lon: Double)] = [(1, 1), (1, 9), (9, 9), (9, 1), (1, 1)]
        let square: [(lat: Double, lon: Double)] = [(0, 0), (0, 10), (10, 10), (10, 0), (0, 0)]
        let edge = try XCTUnwrap(RingInterior.point(square, holes: [own]))
        XCTAssertTrue(edge.lon < 1 || edge.lon > 9, "\(edge)")
    }

    /// The centroid is in the hole, whichever side of 180 deg each of them begins on.
    func testAHoleAcross180IsNoGround() throws {
        let ring: [(lat: Double, lon: Double)] = [(0, 178), (0, -178), (4, -178), (4, 178), (0, 178)]
        let hole: [(lat: Double, lon: Double)] = [(1, -179), (3, -179), (3, 179), (1, 179), (1, -179)]
        let other: [(lat: Double, lon: Double)] = [(3, 179), (1, 179), (1, -179), (3, -179), (3, 179)]
        for hole in [hole, other] {
            let point = try XCTUnwrap(RingInterior.point(ring, holes: [hole]))
            XCTAssertEqual(point.lat, 2, accuracy: 1e-9)
            XCTAssertEqual(abs(point.lon), 178.5, accuracy: 1e-9)
        }
    }

    /// Open rings lack a node in the extract. The widest stretch is the second one.
    func testAnOpenRingHasItsPointInside() throws {
        let triangle = try XCTUnwrap(RingInterior.point([(0, 0), (0, 9), (9, 0)]))
        XCTAssertEqual(triangle.lat, 3, accuracy: 1e-9)
        XCTAssertEqual(triangle.lon, 3, accuracy: 1e-9)
        let u: [(lat: Double, lon: Double)] = [(0, 0), (0, 20), (10, 20), (10, 14), (2, 14), (2, 2), (10, 2), (10, 0)]
        let point = try XCTUnwrap(RingInterior.point(u))
        XCTAssertTrue((14...20).contains(point.lon), "\(point)")
    }

    /// Its longitudes are at both ends of the range.
    func testARingAcross180IsNotRoundTheEarth() throws {
        for (west, inside) in [(179.98, 179.99), (179.99, -180), (179.995, -179.995)] {
            let east = west + 0.02 > 180 ? west + 0.02 - 360 : west + 0.02
            let ring: [(lat: Double, lon: Double)] = [(70, west), (70, east), (70.01, east), (70.01, west)]
            XCTAssertEqual(RingInterior.area(ring), 0.0002, accuracy: 1e-9)
            let point = try XCTUnwrap(RingInterior.point(ring))
            XCTAssertEqual(abs(point.lon), abs(inside), accuracy: 1e-9, "\(west)")
            XCTAssertEqual(point.lat, 70.005, accuracy: 1e-9)
            XCTAssertTrue((-180...180).contains(point.lon))
        }
    }

    /// The latitude of the centroid is in the hole.
    func testWithNoGroundAtTheCentroidThePointIsAtTheMiddle() throws {
        // A bow tie with its wings of nearly the same area, and so a centroid far away.
        let bow: [(lat: Double, lon: Double)] = [(0, 0), (4, 4), (4, 0), (0, 4.4), (0, 0)]
        let point = try XCTUnwrap(RingInterior.point(bow))
        XCTAssertEqual(point.lat, 2, accuracy: 1e-9)
        XCTAssertTrue((1.9...2.3).contains(point.lon), "\(point)")
        let line = try XCTUnwrap(RingInterior.point([(1, 1), (3, 3), (1, 1)]))
        XCTAssertEqual(line.lat, 2)
        XCTAssertEqual(line.lon, 2)
    }
}

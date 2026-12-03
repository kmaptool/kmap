import XCTest

@testable import kmap

final class RingPlaceTests: XCTestCase {
    func testAPlaceAndItsFileFitOneWordAtTheEdgesOfTheMap() {
        let edge = MapUnits.halfCircle
        for (lat, lon, file) in [(edge, -edge, 0), (-edge, edge, RingPlace.mostFiles - 1), (0, 0, 3)] {
            let place = RingPlace(point: MapPoint(lat: lat, lon: lon), file: file)
            XCTAssertNotEqual(place.word, 0, "0 is a free slot")
            XCTAssertEqual(RingPlace(word: place.word), place)
        }
        XCTAssertNil(RingPlace(word: 0))
    }
}

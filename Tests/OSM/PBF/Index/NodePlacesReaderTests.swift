import XCTest

@testable import kmap

final class NodePlacesReaderTests: PBFTestCase {
    func testThePlacesOfTheWantedNodesAreFound() throws {
        let writer = try PBFWriter(to: path())
        writer.nodes((1...100).map { PBFNode(id: $0, lat: Double($0) / 10, lon: 0, tags: []) })
        try writer.finish()
        let places = try NodePlacesReader(reader: PBFReader(url: path())).places(of: [3, 50, 200])
        XCTAssertEqual(places.place(of: 3)?.lat, 0.3)
        XCTAssertEqual(places.place(of: 50)?.lat, 5)
        XCTAssertNil(places.place(of: 200))
    }
}

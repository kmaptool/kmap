import XCTest

@testable import kmap

final class NodePlacesReaderTests: PBFTestCase {
    func testThePlacesAndTheEndsOfAFileAreFound() throws {
        let writer = try PBFWriter(to: path())
        for first in stride(from: Int64(1), through: 91, by: 10) {
            writer.nodes(
                (first..<(first + 10)).map { id in
                    let tags = id % 20 == 5 ? [("noexit", "yes")] : id % 20 == 7 ? [("barrier", "gate")] : []
                    return PBFNode(id: id, lat: Double(id) / 10, lon: 0, tags: tags)
                }
            )
        }
        try writer.finish()
        let reader = NodePlacesReader(reader: PBFReader(url: path()))
        for places in [
            try reader.places(of: [3, 50, 200]), try reader.placesAndEnds(of: [3, 50, 200], slice: 60..<80).places
        ] {
            XCTAssertEqual(places.place(of: 3)?.lat, 0.3)
            XCTAssertEqual(places.place(of: 50)?.lat, 5)
            XCTAssertNil(places.place(of: 200))
        }
        let ends = try reader.placesAndEnds(of: [], slice: 60..<80)
        XCTAssertEqual(ends.noExit, [5, 25, 45, 65, 85])
        XCTAssertEqual(ends.gates, [7, 27, 47, 67, 87])
    }

    func testTheFirstFreeIDIsAboveThoseOfItsSlice() throws {
        let writer = try PBFWriter(to: path())
        writer.nodes([1, 60, 62, 80, .max].map { PBFNode(id: $0, lat: 0, lon: 0, tags: []) })
        try writer.finish()
        let reader = NodePlacesReader(reader: PBFReader(url: path()))
        XCTAssertEqual(try reader.placesAndEnds(of: [], slice: 60..<80).free, 63)
        XCTAssertEqual(try reader.placesAndEnds(of: [], slice: 10..<20).free, 10)
        XCTAssertEqual(try reader.placesAndEnds(of: [5, 12, 70, 90], slice: 60..<80).free, 71)
    }
}

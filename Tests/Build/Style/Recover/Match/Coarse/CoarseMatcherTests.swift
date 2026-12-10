import XCTest

@testable import kmap

final class CoarseMatcherTests: MatchTestCase {
    func testAPointOnAZoomedOutLevelIsNamedByItsCell() async throws {
        let url = folder.appendingPathComponent("places.osm.pbf")
        let writer = try PBFWriter(to: url)
        writer.header()
        let at = spot(7)
        writer.nodes([
            PBFWriter.Node(
                id: 70,
                lat: at.lat,
                lon: at.lon,
                tags: [("place", "village"), ("name", "Село")]
            )
        ])
        try writer.finish()
        let index = try GroundIndex(
            extract: url,
            frame: BBox(minLon: 33, minLat: 44, maxLon: 35, maxLat: 45)
        )
        // The point as resolution 22 stores it, on a lattice 4 units wide.
        var dump = ElementDump()
        dump.cells = [GarminGrid.onLattice(cell(7), shift: 2)]
        dump.elements = [DumpedElement(kind: .point, type: 0x0900, from: 0, count: 1)]
        dump.resolutions = [22]
        var evidence = Evidence()
        await CoarseMatcher.match(dump, index: index, into: &evidence)
        let code = evidence.codes["P900"]
        XCTAssertEqual(code?.sources[70]?["place"], "village")
        XCTAssertEqual(code?.resolutions[22], 1)

        var again = Evidence()
        let answered = UnsafeMutableBufferPointer<Bool>.allocate(capacity: dump.count)
        answered.initialize(repeating: false)
        defer { answered.deallocate() }
        await CoarseMatcher.match(dump, index: index, answered: answered, into: &again)
        await CoarseMatcher.match(dump, index: index, answered: answered, into: &again)
        XCTAssertEqual(again.codes["P900"]?.resolutions[22], 1)
    }
}

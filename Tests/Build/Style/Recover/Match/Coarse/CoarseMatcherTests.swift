import XCTest

@testable import kmap

final class CoarseMatcherTests: MatchTestCase {
    func testAPointOnAZoomedOutLevelIsNamedByItsCell() async throws {
        let url = folder.appendingPathComponent("places.osm.pbf")
        let writer = try PBFWriter(to: url)
        writer.header()
        let at = spot(7)
        writer.nodes([
            PBFNode(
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

    func testARingOfTwoMeaningsTellsNeitherZoomedOut() async throws {
        let nodes: [Int64] = [1, 3, 5, 305, 303, 301]
        let ring = nodes + [1]
        var dump = ElementDump()
        dump.cells = ring.map { GarminGrid.onLattice(cell($0), shift: 2) }
        dump.elements = [DumpedElement(kind: .area, type: 0x32, from: 0, count: Int32(ring.count))]
        dump.resolutions = [22]
        for (meaning, sources) in [("wood", nil), ("water", 1)] as [(String, Int?)] {
            let index = try ground(
                nodes: nodes.sorted(),
                ways: [(10, ring, [("natural", "water")])],
                relations: [
                    PBFRelation(
                        id: 100,
                        members: [.init(kind: 1, ref: 10, role: "outer")],
                        tags: [("type", "multipolygon"), ("natural", meaning)]
                    )
                ]
            )
            var evidence = Evidence()
            await CoarseMatcher.match(dump, index: index, into: &evidence)
            XCTAssertEqual(evidence.codes["A32"]?.sources.count, sources, meaning)
        }
    }

    func testAWoodCutAroundAGladeIsNotTheGladeZoomedOut() async throws {
        let glade: [Int64] = [505, 507, 509, 709, 809, 807, 805, 705, 505]
        let piece: [Int64] = [505, 507, 509, 709, 809, 807, 811, 311, 303, 505]
        let index = try ground(
            nodes: Set(glade + piece).sorted(),
            ways: [(10, glade, [("natural", "grassland")])]
        )
        for (ring, sources) in [(glade, 1), (piece, nil)] as [([Int64], Int?)] {
            var dump = ElementDump()
            dump.cells = ring.map { GarminGrid.onLattice(cell($0), shift: 2) }
            dump.elements = [DumpedElement(kind: .area, type: 0x50, from: 0, count: Int32(ring.count))]
            dump.resolutions = [22]
            var evidence = Evidence()
            await CoarseMatcher.match(dump, index: index, into: &evidence)
            XCTAssertEqual(evidence.codes["A50"]?.sources.count, sources)
            XCTAssertEqual(
                evidence.codes["A50"]?.sightings[10]?.extent,
                sources.map { _ in GarminGrid.area(of: dump.cells) }
            )
        }
    }

    func testARiverIsNotTheWaterAroundIt() async throws {
        let line: [Int64] = [1, 3, 5, 305, 303, 301], ring = line + [1]
        for (kind, sources) in [(ElementKind.area, nil), (.line, 1)] as [(ElementKind, Int?)] {
            let index = try ground(nodes: line.sorted(), ways: [(10, line, [("waterway", "river")])])
            var dump = ElementDump()
            dump.cells = ring.map { GarminGrid.onLattice(cell($0), shift: 2) }
            dump.elements = [DumpedElement(kind: kind, type: 0x41, from: 0, count: Int32(ring.count))]
            dump.resolutions = [22]
            var evidence = Evidence()
            await CoarseMatcher.match(dump, index: index, into: &evidence)
            XCTAssertEqual(evidence.codes[Evidence.key(kind, 0x41)]?.sources.count, sources)
        }
    }
}

import XCTest

@testable import kmap

final class GroundIndexTests: MatchTestCase {
    private let frame = BBox(minLon: 34, minLat: 44, maxLon: 35, maxLat: 45)

    func testTheTaggedObjectsInTheFrameAreIndexed() throws {
        XCTAssertEqual(try GroundIndex(extract: extract(), frame: frame).nodes.map(\.id), [1])
    }

    func testAFrameAcross180KeepsBothItsSides() throws {
        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("ground-\(UUID().uuidString.prefix(6))")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appendingPathComponent("seam.osm.pbf")
        let writer = try PBFWriter(to: url)
        writer.header()
        writer.nodes([
            PBFNode(id: 1, lat: -17, lon: 179, tags: [("place", "village")]),
            PBFNode(id: 2, lat: -17, lon: -179, tags: [("place", "village")]),
            PBFNode(id: 3, lat: -17, lon: -170, tags: [("place", "village")])
        ])
        try writer.finish()
        let seam = BBox(minLon: 177, minLat: -20, maxLon: 182, maxLat: -15)
        XCTAssertEqual(try GroundIndex(extract: url, frame: seam).nodes.map(\.id).sorted(), [1, 2])
    }

    func testAWayIsAsNewAsItsLastEditOrThatOfItsRelation() throws {
        let url = try dated(
            ways: [(1, [1, 2], 70), (2, [11, 15, 415, 11], 70), (3, [21, 25, 425, 21], 90), (4, [31, 32], nil)],
            relations: [(5, 2, 80), (6, 3, 80)]
        )
        let index = try GroundIndex(extract: url, frame: frame)
        XCTAssertEqual(
            Dictionary(uniqueKeysWithValues: index.ways.map { ($0.id, $0.edited) }),
            [1: 70, 2: 80, 3: 90, 4: nil]
        )
    }

    func testARaisedStopEndsTheReading() throws {
        let url = try extract()
        let stop = StopFlag()
        stop.raise()
        XCTAssertThrowsError(try GroundIndex(extract: url, frame: frame, stop: stop)) {
            XCTAssertTrue($0 is CancellationError, "\($0)")
        }
    }

    func testABorderSharedByTwoDistrictsIsIndexed() throws {
        let west = PBFRelation(
            id: 100,
            members: [.init(kind: 1, ref: 10, role: "outer")],
            tags: [("type", "boundary"), ("boundary", "administrative"), ("admin_level", "6")]
        )
        let east = PBFRelation(
            id: 101,
            members: [.init(kind: 1, ref: 10, role: "outer")],
            tags: [("type", "boundary"), ("boundary", "administrative"), ("admin_level", "4")]
        )
        let index = try ground(
            nodes: Array(1...6),
            ways: [(10, Array(1...6), [])],
            relations: [west, east]
        )
        XCTAssertEqual(named(Array(1...6), in: index), 10)
        XCTAssertEqual(index.ways.first?.tags["admin_level"], "4", "the wider boundary")
    }

    func testARingOfTwoMeaningsTellsNeither() throws {
        func index(_ wood: [(String, String)]) throws -> GroundIndex {
            try ground(
                nodes: Array(1...6),
                ways: [(10, [1, 2, 3, 4, 5, 6, 1], [("natural", "water")])],
                relations: [
                    PBFRelation(
                        id: 100,
                        members: [.init(kind: 1, ref: 10, role: "outer")],
                        tags: [("type", "multipolygon")] + wood
                    )
                ]
            )
        }
        var match = EvidenceMatch.unmatched
        func evidence(_ index: GroundIndex) -> CodeEvidence? {
            var evidence = Evidence()
            let ring = [1, 2, 3, 4, 5, 6, 1].map(cell)
            match = evidence.record(
                DumpedElement(kind: .area, type: 0x32, from: 0, count: 7),
                chain: ring[...],
                in: index
            )
            return evidence.codes["A32"]
        }
        let shared = try index([("natural", "wood")])
        XCTAssertTrue(shared.isTwofold(0))
        XCTAssertNil(evidence(shared))
        XCTAssertEqual(match, .ambiguous)
        for alike in [[("natural", "water")], []] {
            let index = try index(alike)
            XCTAssertFalse(index.isTwofold(0))
            XCTAssertEqual(evidence(index)?.sources.count, 1)
        }
    }

    func testAWaySharedByAWoodAndABorderIsNobodys() throws {
        let wood = PBFRelation(
            id: 100,
            members: [.init(kind: 1, ref: 10, role: "outer")],
            tags: [("type", "multipolygon"), ("landuse", "forest")]
        )
        let border = PBFRelation(
            id: 101,
            members: [.init(kind: 1, ref: 10, role: "outer")],
            tags: [("type", "boundary"), ("boundary", "administrative")]
        )
        let index = try ground(
            nodes: Array(1...6),
            ways: [(10, Array(1...6), [])],
            relations: [wood, border]
        )
        XCTAssertTrue(index.ways.isEmpty)
    }

    func testAPartOfTheRingOfAHoleIsNobodys() throws {
        func holed(_ parts: [(id: Int64, refs: [Int64], tags: [(String, String)])]) throws -> [Bool] {
            let members = parts.map(\.id)
            return try ground(
                nodes: Array(1...6),
                ways: parts,
                relations: [("wood", "inner"), ("grassland", "outer")].enumerated().map { at, area in
                    PBFRelation(
                        id: Int64(100 + at),
                        members: members.map { .init(kind: 1, ref: $0, role: area.1) },
                        tags: [("type", "multipolygon"), ("natural", area.0)]
                    )
                }
            ).ways.map(\.isTwofold)
        }
        XCTAssertEqual(try holed([(10, [1, 2, 3, 4], []), (11, [4, 5, 6, 1], [])]), [true, true])
        XCTAssertEqual(try holed([(10, [1, 2, 3, 4, 1], [])]), [false], "the side of a whole ring is known")
    }

    func testAnAreaIsDrawnFromARingOnly() throws {
        let line: [Int64] = [1, 2, 3, 4, 5, 6], ring = line + [1]
        let part = PBFRelation(
            id: 100,
            members: [.init(kind: 1, ref: 10, role: "outer")],
            tags: [("type", "multipolygon")]
        )
        for (refs, relations, bounds) in [(line, [], false), (line, [part], true), (ring, [], true)] {
            let index = try ground(nodes: line, ways: [(10, refs, [("waterway", "river")])], relations: relations)
            XCTAssertEqual(index.ways.map(\.boundsArea), [bounds])
            XCTAssertEqual(named(ring, in: index, ring: true), bounds ? 10 : nil)
            XCTAssertEqual(named(line, in: index), 10)
        }
    }

    func testNodesOutOfOrderAreStillFound() throws {
        let index = try ground(nodes: [3, 2, 1], ways: [(10, [1, 2, 3], [("highway", "path")])])
        XCTAssertEqual(named([1, 2, 3], in: index), 10)
    }

    private func extract() throws -> URL {
        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("ground-\(UUID().uuidString.prefix(6))")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appendingPathComponent("places.osm.pbf")
        let writer = try PBFWriter(to: url)
        writer.header()
        writer.nodes([PBFNode(id: 1, lat: 44.5, lon: 34.5, tags: [("place", "village")])])
        try writer.finish()
        return url
    }

    func testAHoleIsKnownByItsRelation() throws {
        let index = try ground(
            nodes: Array(1...8),
            ways: [
                (10, [1, 2, 3, 4, 1], [("natural", "wood")]), (11, [5, 6, 7, 8, 5], [("natural", "water")])
            ],
            relations: [
                PBFRelation(
                    id: 100,
                    members: [.init(kind: 1, ref: 10, role: "outer"), .init(kind: 1, ref: 11, role: "inner")],
                    tags: [("type", "multipolygon")]
                )
            ]
        )
        XCTAssertEqual(index.ways.map(\.id), [10, 11])
        XCTAssertEqual([index.isInner(0), index.isInner(1)], [false, true])
    }
}

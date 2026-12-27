import XCTest

@testable import kmap

final class WaySweepTests: SplitTestCase {
    private func swept(_ inputs: [URL]) throws -> WaySweep {
        try WaySweep.read(SplitInputs(inputs), nodes: placed(inputs, in: sideBySide))
    }

    func testAWayIsInItsTileOrAmongTheSpanningOnes() throws {
        let input = try extract(
            "ways.osm.pbf",
            nodes: [(1, 100), (2, 200), (3, 3900), (4, 4000)],
            ways: [(10, [1, 2]), (11, [2, 3]), (12, [3, 4])]
        )
        var swept = try swept([input])
        XCTAssertEqual(swept.ways.one.value(for: 10), 0)
        XCTAssertEqual(swept.ways.one.value(for: 12), 1)
        XCTAssertEqual(swept.ways.one.value(for: 11), WayTiles.spans)
        XCTAssertEqual(swept.ways.several.mapValues { swept.sets[$0] }, [11: [0, 1]])

        XCTAssertEqual(Array(swept.takeSpanning().keys), [11])
        XCTAssertTrue(swept.ways.several.isEmpty, "handed over, not copied")
    }

    func testARelationReachesTheTilesOfItsWaysAndMissesTheAbsentOnes() throws {
        let input = try extract(
            "relations.osm.pbf",
            nodes: [(1, 100), (2, 200), (3, 3900), (4, 4000)],
            ways: [(10, [1, 2]), (11, [2, 3]), (12, [3, 4])],
            relations: [
                relation(20, ways: [10]), relation(21, ways: [10, 12]), relation(22, ways: [11]),
                relation(23, ways: [12, 99])
            ]
        )
        let relations = try swept([input]).relations
        XCTAssertEqual(relations.mapValues(\.directTiles), [20: [0], 21: [0, 1], 22: [0, 1], 23: [1]])
        XCTAssertEqual(relations.filter(\.value.hasMissingMember).map(\.key), [23])
    }

    /// Way 10 from tile 0 into tile 1, or cut short in tile 0.
    private func copy(_ name: String, long: Bool, relation ways: [Int64]? = nil) throws -> URL {
        try extract(
            name,
            nodes: [(1, 100), (2, 200), (3, 3900)],
            ways: [(10, long ? [1, 2, 3] : [1, 2])],
            relations: ways.map { [relation(20, ways: $0)] } ?? []
        )
    }

    private func relation(_ id: Int64, ways: [Int64]) -> PBFRelation {
        PBFRelation(
            id: id,
            members: ways.map { .init(kind: 1, ref: $0, role: "outer") },
            tags: [("type", "multipolygon")]
        )
    }

    func testOfAWayInTwoFilesTheFirstCopyCountsWhicheverHoldsTheRelation() throws {
        for (relationFirst, relationSecond) in [([10], nil), (nil, [10])] as [([Int64]?, [Int64]?)] {
            let long = try swept([
                copy("a.osm.pbf", long: true, relation: relationFirst),
                copy("b.osm.pbf", long: false, relation: relationSecond)
            ])
            XCTAssertEqual(long.ways.several.mapValues { long.sets[$0] }, [10: [0, 1]])
            XCTAssertEqual(long.relations[20]?.directTiles, [0, 1])
            let short = try swept([
                copy("c.osm.pbf", long: false, relation: relationFirst),
                copy("d.osm.pbf", long: true, relation: relationSecond)
            ])
            XCTAssertTrue(short.ways.several.isEmpty, "only a later copy spans")
            XCTAssertEqual(short.relations[20]?.directTiles, [0])
        }
    }

    func testOfARelationInTwoFilesTheFirstCopyCounts() throws {
        let swept = try swept([
            copy("a.osm.pbf", long: false, relation: [10]), copy("b.osm.pbf", long: false, relation: [10, 11])
        ])
        XCTAssertEqual(swept.relations[20]?.memberWays, [10])
    }

    func testARelationFindsItsWayInALaterFile() throws {
        let first = try extract(
            "a.osm.pbf",
            nodes: [(1, 100), (2, 200)],
            ways: [(10, [1, 2])],
            relations: [relation(20, ways: [10, 11])]
        )
        let second = try extract("b.osm.pbf", nodes: [(3, 3900), (4, 4000)], ways: [(11, [3, 4])])
        let record = try swept([first, second]).relations[20]
        XCTAssertEqual(record?.directTiles, [0, 1])
        XCTAssertEqual(record?.hasMissingMember, false)
    }

    /// Way 10 twice in 1 file: over the border at once, over it by way of a node on it, cut short in
    /// tile 0, beyond the map, and out of it.
    func testOfAWayRepeatedInAFileTheLastCopyCounts() throws {
        let copies: [(refs: [Int64], tiles: Set<UInt16>, mayCrossMore: Bool)] = [
            ([1, 2, 3], [0, 1], true), ([1, 4, 3], [0, 1], false), ([1, 2], [0], false), ([9], [], false),
            ([1, 9], [0], true)
        ]
        for (at, one) in copies.enumerated() {
            for (next, last) in copies.enumerated() where at != next {
                let input = try extract(
                    "twice-\(at)-\(next).osm.pbf",
                    nodes: [(1, 100), (2, 200), (3, 3900), (4, 2048), (9, 9000)],
                    ways: [(10, one.refs), (10, last.refs)],
                    relations: [relation(20, ways: [10])]
                )
                let swept = try swept([input])
                XCTAssertEqual(swept.relations[20]?.directTiles, last.tiles, "\(at) \(next)")
                XCTAssertEqual(swept.spans[10]?.tiles, last.mayCrossMore ? last.tiles : nil, "\(at) \(next)")
            }
        }
    }

    func testAFirstCopyBeyondTheMapKeepsTheLaterOnesOut() throws {
        let beyond = try extract("a.osm.pbf", nodes: [(9, 9000)], ways: [(10, [9])])
        let within = try extract(
            "b.osm.pbf",
            nodes: [(1, 100), (3, 3900)],
            ways: [(10, [1, 3])],
            relations: [relation(20, ways: [10])]
        )
        let both = try swept([beyond, within])
        XCTAssertEqual(both.ways.several, [10: TileSets.empty])
        XCTAssertEqual(both.spanningCount, 0)
        XCTAssertEqual(both.relations[20]?.hasMissingMember, false)
        XCTAssertEqual(both.relations[20]?.directTiles, [])
        XCTAssertEqual(try swept([beyond]).ways.place(of: 10), .beyond(.east))
        XCTAssertTrue(try swept([beyond]).ways.several.isEmpty)
        XCTAssertTrue(try swept([beyond, beyond]).ways.several.isEmpty, "only a way with another copy is held")
    }
}

import XCTest

@testable import kmap

final class BlockRebuilderTests: XCTestCase {
    private let road = [("highway", "track")]

    private func blocks(
        labels: LabelRules = LabelRules(),
        tables: RewriteTables = RewriteTables(),
        _ write: (PBFWriter) -> Void
    ) throws -> [RewriteBlock] {
        let rebuilder = BlockRebuilder(tables: tables, labels: labels)
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("rebuilt-\(UUID().uuidString).pbf")
        defer { FileTools.removeIfPresent(url) }
        let writer = try PBFWriter(to: url)
        write(writer)
        try writer.finish()
        return try Data(contentsOf: url).withUnsafeBytes { file in
            try PBFBlobs.data(in: file).map { blob in
                var buffers = DecodeBuffers()
                return try InflatedBlob(blob).withBytes { try RewriteBlock($0, buffers: &buffers, for: rebuilder) }
            }
        }
    }

    private func rebuilt(_ ways: [PBFWay], _ tables: RewriteTables) throws -> RebuiltBlock? {
        let block = try XCTUnwrap(blocks { $0.ways(ways) }.first)
        return BlockRebuilder(tables: tables, labels: LabelRules()).rebuild(block)
    }

    func testABlockWithoutChangesIsEmpty() throws {
        let ways = [PBFWay(id: 1, refs: [10, 20, 30], tags: road)]
        XCTAssertNil(try rebuilt(ways, RewriteTables()))
        // A node and a way may have 1 id.
        let others = RewriteTables(
            moves: [1: (lat: 1, lon: 1)],
            merges: [99: 10],
            inserts: [10: [WayInsert(7, at: 0, of: [10, 20], place: .at(0.5))]],
            barriers: [1: .minor]
        )
        XCTAssertNil(try rebuilt(ways, others))
        XCTAssertNotNil(try rebuilt(ways, RewriteTables(merges: [20: 21])))
    }

    func testOnlyAMovedNodeChangesItsPlace() throws {
        let nodes = [1, 2].map { PBFNode(id: $0, lat: 44.5, lon: 33.5, tags: []) }
        let block = try XCTUnwrap(blocks { $0.nodes(nodes) }.first)
        let tables = RewriteTables(moves: [2: (lat: 10.0, lon: 20.0)])
        let moved = try XCTUnwrap(BlockRebuilder(tables: tables, labels: LabelRules()).rebuild(block)).nodes.rows
        XCTAssertEqual(moved[0].lat, 44.5, accuracy: 1e-9)
        XCTAssertEqual(moved[1].lat, 10.0)
        XCTAssertEqual(moved[1].lon, 20.0)
    }

    func testAMarkedNodeHasItsTagsAndIsCounted() throws {
        let nodes = [1, 2, 3].map { PBFNode(id: $0, lat: 44.5, lon: 33.5, tags: [("barrier", "gate")]) }
        let block = try XCTUnwrap(blocks { $0.nodes(nodes) }.first)
        let tables = RewriteTables(barriers: [1: .minor, 3: .path], ferrataEnds: [3])
        let out = try XCTUnwrap(BlockRebuilder(tables: tables, labels: LabelRules()).rebuild(block))
        XCTAssertEqual((0..<3).map { out.nodes.pairs(at: $0).count }, [2, 1, 3])
        XCTAssertEqual(out.nodes.pairs(at: 2).map(\.0), ["barrier", KmapTag.barrier, KmapTag.ferrataEnd])
        XCTAssertEqual(out.tally.barriers, 2)
        XCTAssertEqual(out.tally.ferrataEnds, 1)
    }

    func testARepeatedVenueIsMarked() throws {
        let ways = [1, 2].map { PBFWay(id: $0, refs: [10, 20, 10], tags: [("tourism", "hotel")]) }
        let out = try XCTUnwrap(rebuilt(ways, RewriteTables(repeatedVenues: RepeatedVenues([.way(2), .relation(1)]))))
        XCTAssertEqual((0..<2).map { out.ways.pairs(at: $0).last?.0 }, ["tourism", KmapTag.repeatedVenue])
        XCTAssertEqual(out.tally.repeatedVenues, 1)
    }

    /// Each has a street, and the first one a number too.
    func testAPlaceThatStaysGetsWhatItLacks() throws {
        let full = [("addr:street", "S"), ("addr:housenumber", "5")], half = [full[0]]
        let square = PBFMember(kind: 1, ref: 5, role: "outer")
        let written = try blocks(tables: RewriteTables(repeatedVenues: RepeatedVenues([.relation(9)]))) { writer in
            writer.nodes([1, 2, 3].map { PBFNode(id: $0, lat: 44.5, lon: 33.5, tags: $0 == 1 ? full : half) })
            writer.ways([1, 2, 3].map { PBFWay(id: $0, refs: [10, 20, 10], tags: $0 == 1 ? full : half) })
            writer.relations([1, 2, 3].map { PBFRelation(id: $0, members: [square], tags: $0 == 1 ? full : half) })
        }
        let places: [(Int64) -> VenueKeeper] = [{ .node($0) }, { .area(.way($0)) }, { .area(.relation($0)) }]
        for (at, place) in places.enumerated() {
            let contact = VenueContact(full),
                tables = RewriteTables(venueContacts: [place(1): [contact], place(2): [contact]])
            let rebuilder = BlockRebuilder(tables: tables, labels: LabelRules())
            XCTAssertEqual(rebuilder.mayChangeRelations, at == 2)
            let out = written.compactMap(rebuilder.rebuild)
            XCTAssertEqual(out.map(\.tally.venueContacts), [1])
            let tags = out.flatMap { block in
                at == 0
                    ? (0..<3).map(block.nodes.pairs)
                    : at == 1 ? (0..<3).map(block.ways.pairs) : (0..<3).map(block.relations.pairs)
            }
            XCTAssertEqual(tags.map(\.count), [2, 3, 1])
            XCTAssertEqual(tags[1].suffix(2).map(\.1), ["5", "yes"])
            XCTAssertEqual(tags[1].last?.0, KmapTag.movedNumber)
        }
    }

    /// The number is its own, and in the search already.
    func testAPlaceThatGetsOnlyACityIsSearchedForAsBefore() throws {
        let contact = VenueContact([("addr:housenumber", "5"), ("addr:city", "C")])
        let tables = RewriteTables(venueContacts: [.node(1): [contact]])
        let node = PBFNode(id: 1, lat: 45, lon: 33, tags: [("addr:housenumber", "5")])
        let out = try blocks(tables: tables) { $0.nodes([node]) }
            .compactMap(BlockRebuilder(tables: tables, labels: LabelRules()).rebuild)
        XCTAssertEqual(try XCTUnwrap(out.first).nodes.pairs(at: 0).map(\.0), ["addr:housenumber", "addr:city"])
    }

    /// With no rule for the labels.
    func testARepeatedVenueOfAMultipolygonIsMarked() throws {
        let relations = [1, 2].map { id in
            PBFRelation(id: id, members: [PBFMember(kind: 1, ref: 5, role: "outer")], tags: [("tourism", "hotel")])
        }
        let tables = RewriteTables(repeatedVenues: RepeatedVenues([.relation(2), .way(1)]))
        let block = try XCTUnwrap(blocks(tables: tables) { $0.relations(relations) }.first)
        let out = try XCTUnwrap(BlockRebuilder(tables: tables, labels: LabelRules()).rebuild(block)).relations
        XCTAssertEqual((0..<2).map { out.pairs(at: $0).last?.0 }, ["tourism", KmapTag.repeatedVenue])
        XCTAssertEqual(out.members.map(\.ref), [5, 5])
    }

    func testARelationIsWrittenAgainWithItsMembers() throws {
        let members = [PBFMember(kind: 1, ref: 5, role: "outer"), PBFMember(kind: 0, ref: 7, role: "")]
        let relation = PBFRelation(id: 3, members: members, tags: [("name", "Spring"), ("description", "spring")])
        let labels = LabelRules(dropsRepeatedDescriptions: true)
        let block = try XCTUnwrap(blocks(labels: labels) { $0.relations([relation]) }.first)
        let out = try XCTUnwrap(BlockRebuilder(tables: RewriteTables(), labels: labels).rebuild(block))
        XCTAssertEqual(out.relations.members.map(\.ref), [5, 7])
        XCTAssertEqual(out.relations.members.map { out.relations.strings[Int($0.role)] }, ["outer", ""])
        XCTAssertEqual(out.relations.pairs(at: 0).map(\.0), ["name"])
        XCTAssertEqual(out.tally.droppedDescriptions, 1)
    }

    /// An open way is labelled with its kind beside an operator: the description repeats it.
    func testAWayIsJudgedOpenByItsRefsAfterTheRepair() throws {
        let pier = [("man_made", "pier"), ("operator", "Порт"), ("description", "Пирс")]
        let ways = [PBFWay(id: 1, refs: [1, 2, 3], tags: pier), PBFWay(id: 2, refs: [1, 2, 3, 1], tags: pier)]
        let labels = LabelRules(dropsRepeatedDescriptions: true)
        let block = try XCTUnwrap(blocks(labels: labels) { $0.ways(ways) }.first)
        func left(_ tables: RewriteTables) throws -> [Int] {
            let out = try XCTUnwrap(BlockRebuilder(tables: tables, labels: labels).rebuild(block)).ways
            return (0..<2).map { out.pairs(at: $0).count }
        }
        XCTAssertEqual(try left(RewriteTables()), [2, 3])
        // Lengthened at its start, the ring is open.
        let opened = RewriteTables(inserts: [
            2: [WayInsert(9, at: 0, of: [1, 2], place: .before)]
        ])
        XCTAssertEqual(try left(opened), [2, 2])
    }

    func testTheObjectsAroundAChangedOneAreKept() throws {
        let relations = (1...5).map { id in
            PBFRelation(
                id: id,
                members: [PBFMember(kind: 1, ref: id * 10, role: "r\(id)")],
                tags: [("name", "A"), (id == 3 ? "description" : "note", "a")]
            )
        }
        let labels = LabelRules(dropsRepeatedDescriptions: true)
        let block = try XCTUnwrap(blocks(labels: labels) { $0.relations(relations) }.first)
        let out = try XCTUnwrap(BlockRebuilder(tables: RewriteTables(), labels: labels).rebuild(block)).relations
        XCTAssertEqual(out.rows.map(\.id), [1, 2, 3, 4, 5])
        XCTAssertEqual(out.members.map(\.ref), [10, 20, 30, 40, 50])
        XCTAssertEqual((0..<5).map { out.pairs(at: $0).count }, [2, 2, 1, 2, 2])
    }

    func testANodeMovedAndRelabelledHasBothChanges() throws {
        let node = PBFNode(id: 1, lat: 44.5, lon: 33.5, tags: [("name", "A"), ("description", "a")])
        let labels = LabelRules(dropsRepeatedDescriptions: true)
        let block = try XCTUnwrap(blocks(labels: labels) { $0.nodes([node]) }.first)
        let tables = RewriteTables(moves: [1: (lat: 10, lon: 20)])
        let out = try XCTUnwrap(BlockRebuilder(tables: tables, labels: labels).rebuild(block)).nodes
        XCTAssertEqual(out.rows[0].lat, 10)
        XCTAssertEqual(out.rows[0].lon, 20)
        XCTAssertEqual(out.pairs(at: 0).map(\.0), ["name"])
    }
}

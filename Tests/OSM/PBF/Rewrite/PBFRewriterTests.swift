import XCTest

@testable import kmap

final class PBFRewriterTests: PBFTestCase {
    @discardableResult
    private func makeExtract(
        _ url: URL,
        nodes: [PBFNode]? = nil,
        ways: [PBFWay]? = nil
    ) throws -> URL {
        let writer = try PBFWriter(to: url)
        writer.header(bbox: BBox(minLon: 33, minLat: 44, maxLon: 34, maxLat: 45))
        writer.nodes(
            nodes
                ?? (1...100).map {
                    PBFNode(
                        id: Int64($0),
                        lat: 44.5 + Double($0) * 1e-4,
                        lon: 33.5,
                        tags: [("name", "node \($0)")]
                    )
                }
        )
        writer.ways(
            ways ?? [
                PBFWay(id: 1000, refs: Array(1...50), tags: [("highway", "track")]),
                PBFWay(id: 1001, refs: Array(51...100), tags: [("highway", "path")])
            ]
        )
        try writer.finish()
        return url
    }

    private func rewriter(_ source: URL) -> PBFRewriter {
        PBFRewriter(url: source, plan: RepairPlan(), language: "")
    }

    func testAnExtractWithNothingToRepairComesOutWithEveryObjectIntact() throws {
        let source = try makeExtract(path("in.osm.pbf"))
        let out = path("out.osm.pbf")
        let tally = try {
            let made = rewriter(source); return try made.write(to: out)
        }()

        let before = try read(source)
        let after = try read(out)
        XCTAssertEqual(after.nodes.map(\.id), before.nodes.map(\.id))
        XCTAssertEqual(after.ways.map(\.id), before.ways.map(\.id))
        XCTAssertEqual(after.ways.first?.refs, before.ways.first?.refs)
        XCTAssertEqual(after.nodes[0].tags.map(\.1), ["node 1"])
        XCTAssertGreaterThan(tally.copied, 0)
        XCTAssertEqual(tally.rebuilt, 0)
    }

    func testTheHeaderTravelsWithTheFile() throws {
        let source = try makeExtract(path("in.osm.pbf"))
        let out = path("out.osm.pbf")
        _ = try {
            let made = rewriter(source); return try made.write(to: out)
        }()
        let box = try PBFReader(url: out).headerBBox()
        XCTAssertEqual(box?.minLat ?? 0, 44, accuracy: 1e-9)
        XCTAssertEqual(box?.maxLon ?? 0, 34, accuracy: 1e-9)
    }

    func testManyBlocksAllComeThroughInOrder() throws {
        // More than a batch.
        let source = path("many.osm.pbf")
        let writer = try PBFWriter(to: source)
        writer.header()
        for batch in 0..<30 {
            writer.nodes(
                (0..<1000).map {
                    PBFNode(id: Int64(batch * 1000 + $0 + 1), lat: 44, lon: 33, tags: [])
                }
            )
        }
        try writer.finish()

        let out = path("many-out.osm.pbf")
        _ = try {
            let made = rewriter(source); return try made.write(to: out)
        }()
        XCTAssertEqual(try read(out).nodes.map(\.id), Array(1...30_000))
    }

    func testABarrierNodeIsTaggedWithTheKindOfItsWay() throws {
        let source = try makeExtract(path("in.osm.pbf"))
        let out = path("out.osm.pbf")
        var pass = rewriter(source)
        pass.barriers = [7: .minor, 9: .path]
        let tally = try pass.write(to: out)

        let after = try read(out)
        let seven = after.nodes.first { $0.id == 7 }
        XCTAssertEqual(seven?.tags.first { $0.0 == "kmap:on" }?.1, "minor")
        XCTAssertEqual(
            after.nodes.first { $0.id == 9 }?.tags.first { $0.0 == "kmap:on" }?.1,
            "path"
        )
        XCTAssertNil(after.nodes.first { $0.id == 8 }?.tags.first { $0.0 == "kmap:on" })
        XCTAssertEqual(tally.barriers, 2)
        XCTAssertEqual(after.nodes.count, 100)
    }

    func testTheEndsOfAViaFerrataAreMarkedForTheIcon() throws {
        let source = try makeExtract(path("in.osm.pbf"))
        let out = path("out.osm.pbf")
        var pass = rewriter(source)
        pass.ferrataEnds = [7, 9]
        let tally = try pass.write(to: out)

        let after = try read(out)
        for id in [7, 9] as [Int64] {
            XCTAssertEqual(after.nodes.first { $0.id == id }?.tags.first { $0.0 == "kmap:ferrata_end" }?.1, "yes")
        }
        XCTAssertNil(after.nodes.first { $0.id == 8 }?.tags.first { $0.0 == "kmap:ferrata_end" })
        XCTAssertEqual(tally.ferrataEnds, 2)
        XCTAssertEqual(tally.barriers, 0, "not counted as barriers")
    }

    func testAnAreaThatRepeatsAVenueIsMarkedForTheStyle() throws {
        let source = try makeExtract(path("in.osm.pbf"))
        let out = path("out.osm.pbf")
        var pass = rewriter(source)
        pass.venues.add(.way(1000), RepeatedVenue(within: [.node(1)], contact: VenueContact()))
        let tally = try pass.write(to: out)

        let after = try read(out)
        XCTAssertEqual(
            after.ways.first { $0.id == 1000 }?
                .tags.first { $0.0 == "kmap:dup_venue" }?.1,
            "yes"
        )
        XCTAssertNil(
            after.ways.first { $0.id == 1001 }?
                .tags.first { $0.0 == "kmap:dup_venue" }
        )
        XCTAssertEqual(tally.repeatedVenues, 1)
    }

    func testADescriptionThatOnlyRepeatsTheNameIsDropped() throws {
        let source = try makeExtract(
            path("in.osm.pbf"),
            nodes: [
                PBFNode(
                    id: 1,
                    lat: 44,
                    lon: 33,
                    tags: [("name", "Родник"), ("description", "Родник")]
                ),
                PBFNode(
                    id: 2,
                    lat: 44,
                    lon: 33,
                    tags: [("name", "Родник"), ("description", "вода круглый год")]
                )
            ],
            ways: []
        )
        let out = path("out.osm.pbf")
        var pass = rewriter(source)
        pass.labels.dropsRepeatedDescriptions = true
        let tally = try pass.write(to: out)

        let after = try read(out)
        XCTAssertNil(after.nodes.first { $0.id == 1 }?.tags.first { $0.0 == "description" })
        XCTAssertEqual(
            after.nodes.first { $0.id == 2 }?
                .tags.first { $0.0 == "description" }?.1,
            "вода круглый год"
        )
        XCTAssertEqual(tally.droppedDescriptions, 1)
    }

    func testARelationIsTidiedAndCleanedWithItsMembersKept() throws {
        let source = path("in.osm.pbf")
        let writer = try PBFWriter(to: source)
        writer.header(bbox: BBox(minLon: 33, minLat: 44, maxLon: 34, maxLat: 45))
        writer.nodes((1...4).map { PBFNode(id: Int64($0), lat: 44 + Double($0) * 1e-3, lon: 33, tags: []) })
        writer.ways([PBFWay(id: 10, refs: [1, 2, 3, 4, 1], tags: [])])
        writer.relations([
            PBFRelation(
                id: 100,
                members: [.init(kind: 1, ref: 10, role: "outer")],
                tags: [("type", "multipolygon"), ("name", "Гостиница КрАО \u{2B50}"), ("description", "Гостиница")]
            ),
            PBFRelation(
                id: 101,
                members: [.init(kind: 0, ref: 1, role: ""), .init(kind: 1, ref: 10, role: "inner")],
                tags: [("type", "multipolygon"), ("name", "Пляж"), ("description", "платный")]
            )
        ])
        try writer.finish()

        let out = path("out.osm.pbf")
        var pass = rewriter(source)
        pass.labels.dropsRepeatedDescriptions = true
        pass.labels.cleans = true
        let tally = try pass.write(to: out)

        let relations = try read(out).relations
        XCTAssertEqual(relations.map(\.id), [100, 101])
        XCTAssertEqual(relations[0].tags.map(\.1), ["multipolygon", "Гостиница КрАО"])
        XCTAssertEqual(relations[1].tags.map(\.1), ["multipolygon", "Пляж", "платный"])
        XCTAssertEqual(relations[0].roles, ["outer"])
        XCTAssertEqual(relations[1].kinds, [0, 1])
        XCTAssertEqual(relations[1].ids, [1, 10])
        XCTAssertEqual(relations[1].roles, ["", "inner"])
        XCTAssertEqual(tally.droppedDescriptions, 1)
    }

    func testWithNothingToTidyTheBlocksAreStillOnlyCopied() throws {
        let source = try makeExtract(path("in.osm.pbf"))
        let out = path("out.osm.pbf")
        var pass = rewriter(source)
        pass.labels.dropsRepeatedDescriptions = true  // on, but nothing in the file matches
        let tally = try pass.write(to: out)
        XCTAssertEqual(tally.rebuilt, 0)
        XCTAssertEqual(try read(out).nodes.count, 100)
    }

    func testContourFilesAreFoldedInWithTheirNodesBeforeTheirWays() throws {
        let source = try makeExtract(path("in.osm.pbf"))
        let contours = path("contours.osm.pbf")
        let writer = try PBFWriter(to: contours)
        writer.header()
        writer.nodes(
            (1...20).map {
                PBFNode(id: 5_000_000 + Int64($0), lat: 44.6, lon: 33.6, tags: [])
            }
        )
        writer.ways([
            PBFWay(
                id: 6_000_000,
                refs: (1...20).map { 5_000_000 + Int64($0) },
                tags: [("contour", "elevation"), ("ele", "100")]
            )
        ])
        try writer.finish()

        let out = path("out.osm.pbf")
        var pass = rewriter(source)
        pass.contours = [contours]
        let tally = try pass.write(to: out)

        let after = try read(out)
        XCTAssertTrue(after.nodes.contains { $0.id == 5_000_001 })
        XCTAssertTrue(after.ways.contains { $0.id == 6_000_000 })
        XCTAssertEqual(tally.contourBlocks, 2)

        var order = ElementSequence()
        try PBFReader(url: out).read(into: &order)
        XCTAssertTrue(order.nodesPrecedeWays, "a node after the first way")
        XCTAssertEqual(order.seen.last?.id, 6_000_000)
    }

    /// The ids are to ascend for the fast lookups of the split.
    func testIdsAscendWithBothContoursAndInventedObjects() throws {
        let source = try makeExtract(path("in.osm.pbf"))
        let contours = path("contours.osm.pbf")
        let writer = try PBFWriter(to: contours)
        writer.header()
        let base = ContourOutput.nodeIDBase
        writer.nodes((1...3).map { PBFNode(id: base + Int64($0), lat: 44.6, lon: 33.6, tags: []) })
        writer.ways([
            PBFWay(id: ContourOutput.wayIDBase, refs: [base + 1, base + 2], tags: [("contour", "elevation")])
        ])
        try writer.finish()

        var plan = RepairPlan()
        plan.bridges = [
            RepairBridge(
                node: 1 << 40,
                lat: 44.51,
                lon: 33.51,
                end: 50,
                word: "kerb",
                height: 0,
                length: 3,
                middle: (44.505, 33.505)
            )
        ]
        var pass = PBFRewriter(url: source, plan: plan, language: "")
        pass.contours = [contours]
        let out = path("out.osm.pbf")
        let tally = try pass.write(to: out)
        XCTAssertEqual(tally.addedWays, 1)

        var order = ElementSequence()
        try PBFReader(url: out).read(into: &order)
        let nodes = order.seen.filter { $0.kind == "n" }.map(\.id)
        let ways = order.seen.filter { $0.kind == "w" }.map(\.id)
        XCTAssertEqual(nodes, nodes.sorted())
        XCTAssertEqual(ways, ways.sorted())
        XCTAssertEqual(ways, [1000, 1001, 1 << 40, ContourOutput.wayIDBase])
        XCTAssertTrue(order.nodesPrecedeWays)
    }

    func testAMixedBlockKeepsTheAddedNodesBetweenItsNodesAndItsWays() throws {
        let source = path("mixed.osm.pbf")
        let block = PBFBytes.mixedBlock(
            nodes: [(1, 44.5, 33.5), (2, 44.6, 33.5), (3, 44.7, 33.5)],
            ways: [(10, [1, 2, 3])]
        )
        try FileTools.write(
            Data(PBFBytes.rawBlob(kind: "OSMHeader", payload: []) + PBFBytes.rawBlob(kind: "OSMData", payload: block)),
            to: source
        )
        let contours = path("contours.osm.pbf")
        let writer = try PBFWriter(to: contours)
        writer.header()
        writer.nodes([PBFNode(id: 5_000_001, lat: 44.6, lon: 33.6, tags: [])])
        writer.ways([PBFWay(id: 6_000_000, refs: [5_000_001], tags: [("contour", "elevation")])])
        try writer.finish()

        let out = path("out.osm.pbf")
        var pass = rewriter(source)
        pass.contours = [contours]
        _ = try pass.write(to: out)

        var order = ElementSequence()
        try PBFReader(url: out).read(into: &order)
        XCTAssertEqual(order.seen.map(\.id), [1, 2, 3, 5_000_001, 10, 6_000_000])
        XCTAssertTrue(order.nodesPrecedeWays)
    }

    /// Copied as it is, or written in parts where something changes or is added between them.
    func testABlockOfEveryKindLosesNothing() throws {
        let source = path("mixed.osm.pbf")
        let block = PBFBytes.mixedBlock(
            nodes: [(1, 44.5, 33.5), (2, 44.6, 33.5)],
            ways: [(10, [1, 2])],
            relations: [20],
            relationTags: [("name", "Гостиница КрАО"), ("description", "Гостиница")]
        )
        try FileTools.write(
            Data(PBFBytes.rawBlob(kind: "OSMHeader", payload: []) + PBFBytes.rawBlob(kind: "OSMData", payload: block)),
            to: source
        )
        let contours = path("contours.osm.pbf")
        let writer = try PBFWriter(to: contours)
        writer.nodes([PBFNode(id: 5_000_001, lat: 44.6, lon: 33.6, tags: [])])
        writer.ways([PBFWay(id: 6_000_000, refs: [5_000_001], tags: [])])
        try writer.finish()

        func written(_ change: (inout PBFRewriter) -> Void) throws -> (tally: RewriteTally, ids: [Int64], tags: Int) {
            var pass = rewriter(source)
            change(&pass)
            let tally = try pass.write(to: path("out.osm.pbf"))
            var order = ElementSequence()
            try PBFReader(url: path("out.osm.pbf")).read(into: &order)
            return (tally, order.seen.map(\.id), try read(path("out.osm.pbf")).relations[0].tags.count)
        }
        let copied = try written { _ in }
        XCTAssertEqual(copied.tally.rebuilt, 0)
        XCTAssertEqual(copied.ids, [1, 2, 10, 20])
        let added = try written { $0.contours = [contours] }
        XCTAssertEqual(added.ids, [1, 2, 5_000_001, 10, 6_000_000, 20])
        XCTAssertEqual(added.tags, 2)
        let moved = try written { $0.barriers = [2: .minor] }
        XCTAssertEqual(moved.ids, [1, 2, 10, 20])
        XCTAssertEqual(moved.tally.barriers, 1)
        let tidied = try written { $0.labels.dropsRepeatedDescriptions = true }
        XCTAssertEqual(tidied.ids, [1, 2, 10, 20])
        XCTAssertEqual(tidied.tags, 1)
    }

    /// Splitter is to have every node before the ways.
    func testWhatIsAddedComesBeforeTheRelationsOfAFileWithoutWays() throws {
        let source = path("in.osm.pbf")
        var writer = try PBFWriter(to: source)
        writer.nodes([PBFNode(id: 1, lat: 44, lon: 33, tags: [])])
        writer.relations([PBFRelation(id: 20, members: [], tags: [])])
        try writer.finish()
        let contours = path("contours.osm.pbf")
        writer = try PBFWriter(to: contours)
        writer.nodes([PBFNode(id: 5_000_001, lat: 44.6, lon: 33.6, tags: [])])
        writer.ways([PBFWay(id: 6_000_000, refs: [5_000_001], tags: [])])
        try writer.finish()
        var pass = rewriter(source)
        pass.contours = [contours]
        _ = try pass.write(to: path("out.osm.pbf"))
        var order = ElementSequence()
        try PBFReader(url: path("out.osm.pbf")).read(into: &order)
        XCTAssertEqual(order.seen.map(\.id), [1, 5_000_001, 6_000_000, 20])
    }

    func testWritingOverTheInputIsRefusedAndTheInputKept() throws {
        let source = try makeExtract(path("in.osm.pbf"))
        let before = try Data(contentsOf: source)
        let spelled = folder.appendingPathComponent("sub/../in.osm.pbf")
        try FileManager.default.createDirectory(at: path("sub"), withIntermediateDirectories: true)
        let pass = rewriter(source)
        XCTAssertThrowsError(try pass.write(to: spelled)) {
            guard case .writesOverItsInput = $0 as? RewriteTrouble else { return XCTFail("\($0)") }
        }
        XCTAssertEqual(try Data(contentsOf: source), before)
        var contoured = rewriter(try makeExtract(path("other.osm.pbf")))
        contoured.contours = [source]
        XCTAssertThrowsError(try contoured.write(to: source)) {
            guard case .writesOverItsInput = $0 as? RewriteTrouble else { return XCTFail("\($0)") }
        }
        XCTAssertThrowsError(try AnnotatePass(source: source, destination: source).run { _ in })
        XCTAssertEqual(try Data(contentsOf: source), before)
    }

    func testATruncatedExtractIsRefusedOrReadShortNeverCrashing() throws {
        // A cut between blobs is only a shorter file.
        let source = try makeExtract(path("in.osm.pbf"))
        let whole = try Data(contentsOf: source)
        let full = try read(source)
        var refused = 0
        for cut in stride(from: 4, to: whole.count, by: max(1, whole.count / 12)) {
            let cutURL = path("cut-\(cut).osm.pbf")
            try FileTools.write(whole.prefix(cut), to: cutURL)
            let made = rewriter(cutURL)
            let outURL = path("out-\(cut).osm.pbf")
            do {
                _ = try made.write(to: outURL)
                let short = try read(outURL)
                XCTAssertLessThanOrEqual(short.nodes.count, full.nodes.count)
                XCTAssertLessThanOrEqual(short.ways.count, full.ways.count)
            } catch {
                refused += 1
            }
        }
        XCTAssertGreaterThan(refused, 0, "no cut landed inside a blob")
    }

    func testANameTheCodePageCannotDrawIsSwapped() throws {
        let source = try makeExtract(
            path("in.osm.pbf"),
            nodes: [
                PBFNode(id: 1, lat: 42.9, lon: 43.4, tags: [("name", "ზოფხიტური"), ("name:en", "Zopkhituri")]),
                PBFNode(id: 2, lat: 42.9, lon: 43.4, tags: [("name", "Ставрополь"), ("name:en", "Stavropol")])
            ],
            ways: []
        )
        let out = path("out.osm.pbf")
        var pass = rewriter(source)
        pass.labels.cleans = true
        pass.labels.nameOrder = ["name:ru", "name", "int_name", "name:en"]
        pass.labels.codePage = CodePage.cyrillic
        let tally = try pass.write(to: out)
        let after = try read(out)
        XCTAssertEqual(after.nodes.first { $0.id == 1 }?.tags.first { $0.0 == "name" }?.1, "Zopkhituri")
        XCTAssertEqual(after.nodes.first { $0.id == 2 }?.tags.first { $0.0 == "name" }?.1, "Ставрополь")
        XCTAssertEqual(tally.renamed, 1)
    }

    /// mkgmap drops the empty tag.
    func testANameEmptiedByCleaningGivesWay() throws {
        let source = try makeExtract(
            path("in.osm.pbf"),
            nodes: [
                PBFNode(
                    id: 1,
                    lat: 42.9,
                    lon: 43.4,
                    tags: [("name:ru", "🏔"), ("name", "ზოფხიტური"), ("name:en", "Zopkhituri")]
                )
            ],
            ways: []
        )
        let out = path("out.osm.pbf")
        var pass = rewriter(source)
        pass.labels.cleans = true
        pass.labels.nameOrder = ["name:ru", "name", "int_name", "name:en"]
        pass.labels.codePage = CodePage.cyrillic
        let tally = try pass.write(to: out)
        let tags = try XCTUnwrap(try read(out).nodes.first?.tags)
        XCTAssertEqual(tags.first { $0.0 == "name" }?.1, "Zopkhituri")
        XCTAssertEqual(tally.renamed, 1)
    }

    func testABlockWhoseNamesReadIsCopied() throws {
        let source = try makeExtract(
            path("in.osm.pbf"),
            nodes: [PBFNode(id: 1, lat: 55.7, lon: 37.6, tags: [("name", "Москва"), ("name:zh", "莫斯科")])],
            ways: []
        )
        var pass = rewriter(source)
        pass.labels.cleans = true
        pass.labels.nameOrder = ["name:ru", "name", "int_name", "name:en"]
        pass.labels.codePage = CodePage.cyrillic
        let tally = try pass.write(to: path("out.osm.pbf"))
        XCTAssertEqual(tally.rebuilt, 0)
        XCTAssertEqual(tally.renamed, 0)
    }

    private func ids(_ url: URL) throws -> [Int64] {
        var order = ElementSequence()
        try PBFReader(url: url).read(into: &order)
        return order.seen.map(\.id)
    }

    /// A link alone, without contours, is put between the objects of a block of every kind.
    func testALinkIsAddedInsideAMixedBlock() throws {
        let source = path("mixed.osm.pbf")
        func blob(_ nodes: [Int64], _ ways: [Int64], _ relations: [Int64]) -> [UInt8] {
            let block = PBFBytes.mixedBlock(
                nodes: nodes.map { ($0, 44, 33) },
                ways: ways.map { ($0, [1, 2]) },
                relations: relations
            )
            return PBFBytes.rawBlob(kind: PBFSchema.dataBlob, payload: block)
        }
        var plan = RepairPlan()
        plan.bridges = [
            RepairBridge(
                node: 1000,
                lat: 44,
                lon: 33,
                end: 2,
                word: "fence",
                height: 1,
                length: 1,
                middle: (lat: 44, lon: 33)
            )
        ]
        // The second file has its nodes apart, so only the ways and the relations share a block.
        for blobs in [blob([1, 2], [10], [20]), blob([1, 2], [], []) + blob([], [10], [20])] {
            try FileTools.write(Data(blobs), to: source)
            let pass = PBFRewriter(url: source, plan: plan, language: "en")
            let tally = try pass.write(to: path("out.osm.pbf"))
            XCTAssertEqual(try ids(path("out.osm.pbf")), [1, 2, 1000, 1001, 10, 1000, 20])
            XCTAssertEqual(tally.addedNodes, 2)
            XCTAssertEqual(tally.addedWays, 1)
        }
        // The nodes are added already.
        try FileTools.write(Data(blob([1, 2], [9], []) + blob([], [10], [20])), to: source)
        let pass = PBFRewriter(url: source, plan: plan, language: "en")
        _ = try pass.write(to: path("out.osm.pbf"))
        XCTAssertEqual(try ids(path("out.osm.pbf")), [1, 2, 1000, 1001, 9, 10, 1000, 20])
    }

    /// Each version of the way may have a node to insert, and either is put where it belongs.
    func testAWayTwiceInTheExtractGetsTheNodesOfBoth() throws {
        let source = try makeExtract(
            path("twice.osm.pbf"),
            nodes: (1...6).map { PBFNode(id: $0, lat: 44, lon: 33 + Double($0) * 1e-3, tags: []) },
            ways: [
                PBFWay(id: 10, refs: [1, 2], tags: [("highway", "path")]),
                PBFWay(id: 10, refs: [3, 4], tags: [("highway", "path")])
            ]
        )
        var plan = RepairPlan()
        for (anchor, node) in [(1, 5), (3, 6)] as [(Int64, Int64)] {
            var change = RepairChange(end: node)
            change.inserts = [(10, WayInsert(node, at: 0, of: [anchor, anchor + 1], place: .at(0.5)), 44, 33)]
            plan.record(change)
        }
        let pass = PBFRewriter(url: source, plan: plan, language: "")
        _ = try pass.write(to: path("out.osm.pbf"))
        XCTAssertEqual(try read(path("out.osm.pbf")).ways.map(\.refs), [[1, 5, 2], [3, 6, 4]])
    }

    /// The contours may be many times the extract.
    func testAStopIsHeardBetweenTheBlobsOfTheContours() throws {
        let source = try makeExtract(path("in.osm.pbf"), nodes: [PBFNode(id: 1, lat: 44, lon: 33, tags: [])])
        for hasNodes in [true, false] {
            let writer = try PBFWriter(to: path("contours.pbf"))
            writer.header()
            for id in Int64(0)..<50 {
                if hasNodes {
                    writer.nodes([PBFNode(id: 1 << 42 + id, lat: 1, lon: 1, tags: [])])
                } else {
                    writer.ways([PBFWay(id: 1 << 42 + id, refs: [1, 1], tags: [])])
                }
            }
            try writer.finish()
            var pass = rewriter(source)
            pass.contours = [path("contours.pbf")]
            let asked = Locked(0)
            // The ways are copied after the search for the nodes.
            let last = hasNodes ? 10 : 70
            pass.shouldStop = { asked.takeNext() >= last }
            XCTAssertThrowsError(try pass.write(to: path("out.osm.pbf"))) { XCTAssertTrue($0 is CancellationError) }
            XCTAssertEqual(asked.takeNext(), last + 1)
            XCTAssertFalse(FileTools.exists(path("out.osm.pbf")))
        }
    }

    /// Blobs of other kinds among the data, past the first batch.
    func testTheCountsAreOfAllTheBlocksAndUnknownBlobsAreCopied() throws {
        let source = path("many.osm.pbf")
        var bytes: [UInt8] = []
        for at in Int64(0)..<100 {
            let block = PBFBytes.mixedBlock(nodes: [(at + 1, 44, 33)], ways: [])
            bytes += PBFBytes.rawBlob(kind: at % 5 == 4 ? "OSMOther" : PBFSchema.dataBlob, payload: block)
        }
        try FileTools.write(Data(bytes), to: source)
        var pass = rewriter(source)
        pass.barriers = [1: .minor, 3: .path, 63: .minor, 98: .path]
        let shares = Locked<[Double]>([])
        pass.progress = ProgressReport { share in shares.withLock { $0.append(share) } }
        let tally = try pass.write(to: path("out.osm.pbf"))
        XCTAssertEqual(tally.barriers, 4)
        XCTAssertEqual(tally.rebuilt, 4)
        XCTAssertEqual(tally.copied, 96)
        XCTAssertEqual(try blobKinds(of: path("out.osm.pbf")).filter { $0 == "OSMOther" }.count, 20)
        XCTAssertEqual(try ids(path("out.osm.pbf")), (Int64(1)...100).filter { $0 % 5 != 0 })
        XCTAssertGreaterThan(shares.withLock { $0.count }, 1)
        XCTAssertEqual(shares.withLock { $0.last }, 1)
    }
}

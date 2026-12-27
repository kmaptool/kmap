import XCTest

@testable import kmap

final class MakeGPITests: XCTestCase {
    private var directory = URL(fileURLWithPath: "/tmp")

    override func setUpWithError() throws {
        directory = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("kmap-gpi-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: directory)
    }

    /// The same extracts give the same bytes.
    func testTheFileIsDatedByItsData() throws {
        let extract = FileManager.default.temporaryDirectory.appendingPathComponent("gpi-date-\(UUID().uuidString)")
        try FileTools.write("x", to: extract)
        defer { FileTools.removeIfPresent(extract) }
        let then = Date(timeIntervalSince1970: 1_700_000_000)
        try FileManager.default.setAttributes([.modificationDate: then], ofItemAtPath: extract.path)
        XCTAssertEqual(MakeGPI.dataDate(of: [extract], environment: [:]), then)
        XCTAssertEqual(
            MakeGPI.dataDate(of: [extract], environment: ["SOURCE_DATE_EPOCH": "1600000000"]),
            Date(timeIntervalSince1970: 1_600_000_000)
        )
    }

    private func scan(
        nodes: [(id: Int64, lat: Double, lon: Double, tags: [(String, String)])],
        ways: [(id: Int64, refs: [Int64], tags: [(String, String)])] = [],
        relations: [PBFRelation] = [],
        exclude: [String] = [],
        prefer: String = "ru"
    ) throws -> [DescribedPlace] {
        let url = directory.appendingPathComponent("in.osm.pbf")
        let writer = try PBFWriter(to: url)
        writer.header()
        writer.nodes(
            nodes.map {
                PBFNode(id: $0.id, lat: $0.lat, lon: $0.lon, tags: $0.tags)
            }
        )
        if !ways.isEmpty {
            writer.ways(ways.map { PBFWay(id: $0.id, refs: $0.refs, tags: $0.tags) })
        }
        if !relations.isEmpty { writer.relations(relations) }
        try writer.finish()

        let rules = PlaceRules(
            language: prefer,
            nameOrder: ["name:" + prefer, "name"],
            codePage: CodePage.utf8,
            hidden: HiddenTags(exclude)
        )
        var found = GPIScan(rules: rules)
        var blocks = WayBlocks()
        try PBFReader(url: url).readNumbered(make: { GPIScan(rules: rules) }) { part, blob in
            blocks.add(part.wayIDs, of: blob)
            found.absorb(part)
            part.clear()
        }
        return try PlaceFinder(scan: found, urls: [url], wayBlocks: [blocks], shouldStop: { false }).places()
    }

    func testTwoOverlappingExtractsWriteABorderPointOnce() throws {
        // Regions of Geofabrik overlap at their borders.
        var urls: [URL] = []
        for name in ["a", "b"] {
            let url = directory.appendingPathComponent("\(name).osm.pbf")
            let writer = try PBFWriter(to: url)
            writer.header()
            writer.nodes([
                PBFNode(
                    id: 1,
                    lat: 44.5,
                    lon: 33.5,
                    tags: [("tourism", "viewpoint"), ("name", "Ай-Петри"), ("description", "вид на море и горы")]
                ),
                PBFNode(
                    id: name == "a" ? 2 : 3,
                    lat: 44.6,
                    lon: 33.6,
                    tags: [("natural", "spring"), ("name", name), ("description", "вода круглый год")]
                )
            ])
            try writer.finish()
            urls.append(url)
        }
        let gpi = MakeGPI(sources: urls, destination: directory.appendingPathComponent("out.gpi"))
        let report = try gpi.run()
        XCTAssertEqual(report.written, 3, "the shared point once, the two others each")
        XCTAssertEqual(report.fromNodes, 3)
    }

    /// 2 extracts of different days have a node and a way in 2 versions.
    func testAnObjectOfTwoExtractsIsWrittenOnce() throws {
        let view = [("tourism", "viewpoint"), ("name", "Rock"), ("description", "A view of the bay")]
        var urls: [URL] = []
        for (name, shift) in [("a", 0.0), ("b", 0.00001)] {
            let url = directory.appendingPathComponent("\(name).osm.pbf")
            let writer = try PBFWriter(to: url)
            writer.header()
            writer.nodes(
                [PBFNode(id: 1, lat: 44.5 + shift, lon: 33.5, tags: view)]
                    + [(0.0, 0.0), (0, 0.1), (0.1, 0.1)].enumerated().map {
                        PBFNode(id: Int64($0) + 2, lat: 45 + shift + $1.0, lon: 33 + $1.1, tags: [])
                    }
            )
            // An id of a way is no id of a node.
            writer.ways([PBFWay(id: 1, refs: [2, 3, 4, 2], tags: view + [("ref", name)])])
            try writer.finish()
            urls.append(url)
        }
        let out = directory.appendingPathComponent("out.gpi")
        let report = try MakeGPI(sources: urls, destination: out).run()
        XCTAssertEqual(report.fromNodes, 1)
        XCTAssertEqual(report.fromAreas, 1)
    }

    /// As on the map.
    func testOfAnObjectRepeatedInAFileTheLastCopyIsWritten() throws {
        func tags(_ name: String) -> [(String, String)] {
            [("tourism", "viewpoint"), ("name", name), ("description", "A view of the bay")]
        }
        let url = directory.appendingPathComponent("twice.osm.pbf"), writer = try PBFWriter(to: url)
        writer.header()
        writer.nodes(
            ["Old node", "New node"].map { PBFNode(id: 1, lat: 44.5, lon: 33.5, tags: tags($0)) }
                + [(0.0, 0.0), (0, 0.1), (0.1, 0.1)].enumerated().map {
                    PBFNode(id: Int64($0) + 2, lat: 45 + $1.0, lon: 33 + $1.1, tags: [])
                }
        )
        writer.ways(["Old area", "New area"].map { PBFWay(id: 1, refs: [2, 3, 4, 2], tags: tags($0)) })
        writer.relations(
            ["Old relation", "New relation"].map {
                PBFRelation(
                    id: 1,
                    members: [.init(kind: 1, ref: 1, role: "outer")],
                    tags: [("type", "multipolygon")] + tags($0)
                )
            }
        )
        try writer.finish()
        let out = directory.appendingPathComponent("twice.gpi")
        XCTAssertEqual(try MakeGPI(sources: [url], destination: out).run().written, 3)
        let bytes = try Data(contentsOf: out)
        for kind in ["node", "area", "relation"] {
            XCTAssertNotNil(bytes.range(of: Data("New \(kind)".utf8)), kind)
            XCTAssertNil(bytes.range(of: Data("Old \(kind)".utf8)), kind)
        }
    }

    func testADescribedNodeBecomesAPoint() throws {
        let points = try scan(nodes: [
            (
                1, 44.5, 33.5,
                [
                    ("natural", "spring"), ("name", "Родник"),
                    ("description", "Вода круглый год, чистая")
                ]
            )
        ])
        XCTAssertEqual(points.count, 1)
        XCTAssertEqual(points[0].text.name, "Родник")
        XCTAssertEqual(points[0].lat, 44.5, accuracy: 1e-6)
    }

    func testANodeWithNoDescriptionIsNotCarried() throws {
        let points = try scan(nodes: [
            (1, 44.5, 33.5, [("natural", "spring"), ("name", "Родник")])
        ])
        XCTAssertTrue(points.isEmpty)
    }

    func testANodeThatIsNotAPlaceOfInterestIsNotCarried() throws {
        let points = try scan(nodes: [
            (1, 44.5, 33.5, [("ref", "42"), ("description", "Просто узел без смысла")])
        ])
        XCTAssertTrue(points.isEmpty)
    }

    func testTheChosenLanguageWinsWhereBothAreThere() throws {
        let points = try scan(nodes: [
            (
                1, 44.5, 33.5,
                [
                    ("tourism", "viewpoint"), ("name", "Вид"),
                    ("description:en", "A wide view over the valley"),
                    ("description:ru", "Широкий вид на долину")
                ]
            )
        ])
        XCTAssertEqual(points.first?.text.description, "Широкий вид на долину")
    }

    func testAnExcludedObjectIsLeftOut() throws {
        // Objects hidden on the map are hidden here too.
        let points = try scan(
            nodes: [
                (
                    1, 44.5, 33.5,
                    [
                        ("amenity", "bench"),
                        ("description", "Скамейка с видом на море")
                    ]
                )
            ],
            exclude: ["amenity=bench"]
        )
        XCTAssertTrue(points.isEmpty)
    }

    func testAWholeKeyCanBeExcluded() throws {
        let points = try scan(
            nodes: [
                (
                    1, 44.5, 33.5,
                    [
                        ("shop", "bakery"),
                        ("description", "Свежий хлеб каждое утро")
                    ]
                )
            ],
            exclude: ["shop=*"]
        )
        XCTAssertTrue(points.isEmpty)
    }

    func testAMultipolygonWhoseRingIsInPiecesIsCarried() throws {
        let points = try scan(
            nodes: [
                (1, 44.0, 33.0, []), (2, 44.0, 33.02, []),
                (3, 44.02, 33.02, []), (4, 44.02, 33.0, [])
            ],
            ways: [(10, [1, 2, 3], []), (11, [3, 4, 1], [])],
            relations: [
                PBFRelation(
                    id: 100,
                    members: [.init(kind: 1, ref: 10, role: "outer"), .init(kind: 1, ref: 11, role: "outer")],
                    tags: [
                        ("type", "multipolygon"), ("tourism", "museum"), ("name", "Музей"),
                        ("description", "Краеведческий музей в старой усадьбе")
                    ]
                )
            ]
        )
        XCTAssertEqual(points.map(\.text.name), ["Музей"])
        XCTAssertEqual(points[0].lat, 44.01, accuracy: 1e-6)
    }

    func testAMultipolygonIsCarried() throws {
        let points = try scan(
            nodes: [
                (1, 44.0, 33.0, []), (2, 44.0, 33.02, []),
                (3, 44.02, 33.02, []), (4, 44.02, 33.0, [])
            ],
            ways: [(10, [1, 2, 3, 4, 1], [])],
            relations: [
                PBFRelation(
                    id: 100,
                    members: [.init(kind: 1, ref: 10, role: "outer")],
                    tags: [
                        ("type", "multipolygon"), ("tourism", "museum"), ("name", "Музей"),
                        ("description", "Краеведческий музей в старой усадьбе")
                    ]
                )
            ]
        )
        XCTAssertEqual(points.map(\.text.name), ["Музей"])
        XCTAssertEqual(points[0].lat, 44.01, accuracy: 1e-6)
    }

    func testAMultipolygonsPointIsNotInItsCourtyard() throws {
        let points = try scan(
            nodes: [
                (1, 44.0, 33.0, []), (2, 44.0, 33.03, []), (3, 44.03, 33.03, []), (4, 44.03, 33.0, []),
                (5, 44.01, 33.01, []), (6, 44.01, 33.02, []), (7, 44.02, 33.02, []), (8, 44.02, 33.01, [])
            ],
            ways: [(10, [1, 2, 3, 4, 1], []), (11, [5, 6, 7, 8, 5], [])],
            relations: [
                PBFRelation(
                    id: 100,
                    members: [.init(kind: 1, ref: 10, role: "outer"), .init(kind: 1, ref: 11, role: "inner")],
                    tags: [
                        ("type", "multipolygon"), ("tourism", "museum"), ("name", "Музей"),
                        ("description", "Краеведческий музей в старой усадьбе")
                    ]
                )
            ]
        )
        let point = try XCTUnwrap(points.first)
        let inYard = point.lat > 44.01 && point.lat < 44.02 && point.lon > 33.01 && point.lon < 33.02
        XCTAssertFalse(inYard, "\(point)")
        XCTAssertTrue(point.lat > 44.0 && point.lat < 44.03 && point.lon > 33.0 && point.lon < 33.03)
    }

    /// As in old mapping. The point of the way itself would be in the yard.
    func testAnOuterWayTaggedAsItsMultipolygonIsWrittenOnce() throws {
        let tags: [(String, String)] = [
            ("tourism", "museum"), ("name", "Музей"), ("description", "Краеведческий музей в старой усадьбе")
        ]
        let points = try scan(
            nodes: [
                (1, 44.0, 33.0, []), (2, 44.0, 33.03, []), (3, 44.03, 33.03, []), (4, 44.03, 33.0, []),
                (5, 44.01, 33.01, []), (6, 44.01, 33.02, []), (7, 44.02, 33.02, []), (8, 44.02, 33.01, [])
            ],
            ways: [(10, [1, 2, 3, 4, 1], tags), (11, [5, 6, 7, 8, 5], [])],
            relations: [
                PBFRelation(
                    id: 100,
                    members: [.init(kind: 1, ref: 10, role: "outer"), .init(kind: 1, ref: 11, role: "inner")],
                    tags: [("type", "multipolygon")] + tags
                )
            ]
        )
        XCTAssertEqual(points.count, 1, "\(points)")
        let point = try XCTUnwrap(points.first)
        XCTAssertFalse(point.lat > 44.01 && point.lat < 44.02 && point.lon > 33.01 && point.lon < 33.02, "\(point)")
    }

    func testTheNameIsTakenInTheMapsLanguage() throws {
        let tags: [(String, String)] = [
            ("tourism", "viewpoint"), ("name", "Вид"), ("name:en", "View"),
            ("description", "Широкий вид на долину")
        ]
        XCTAssertEqual(try scan(nodes: [(1, 44.5, 33.5, tags)], prefer: "en").first?.text.name, "View")
        XCTAssertEqual(try scan(nodes: [(1, 44.5, 33.5, tags)], prefer: "ru").first?.text.name, "Вид")
    }

    func testAnAreaIsCarriedAtTheCentreOfItsBox() throws {
        let points = try scan(
            nodes: [
                (1, 44.0, 33.0, []), (2, 44.0, 33.02, []),
                (3, 44.02, 33.02, []), (4, 44.02, 33.0, [])
            ],
            ways: [
                (
                    10, [1, 2, 3, 4, 1],
                    [
                        ("historic", "ruins"), ("name", "Крепость"),
                        ("description", "Развалины старой крепости")
                    ]
                )
            ]
        )
        XCTAssertEqual(points.count, 1)
        XCTAssertEqual(points[0].lat, 44.01, accuracy: 1e-6)
        XCTAssertEqual(points[0].lon, 33.01, accuracy: 1e-6)
    }

    func testAnUnnamedObjectIsCalledWhatItIs() throws {
        let points = try scan(nodes: [
            (
                1, 44.5, 33.5,
                [
                    ("man_made", "water_well"),
                    ("description", "Старый колодец, вода солоноватая")
                ]
            )
        ])
        // The label of the map.
        XCTAssertEqual(points.first?.text.name, "Колодец")
        // Kinds without a label on the map.
        XCTAssertEqual(KindNames.russian(key: "natural", value: "spring"), "Родник")
        XCTAssertEqual(KindNames.russian(key: "natural", value: "tree"), "Дерево")
        let english = try scan(
            nodes: [(1, 44.5, 33.5, [("man_made", "water_well"), ("description", "Старый колодец, вода солоноватая")])],
            prefer: "en"
        )
        XCTAssertEqual(english.first?.text.name, "water well")
    }

    func testManyDescribedObjectsAcrossManyBlocks() throws {
        var nodes: [(id: Int64, lat: Double, lon: Double, tags: [(String, String)])] = []
        for i in Int64(1)...12_000 {
            nodes.append(
                (
                    i, 44 + Double(i) * 1e-5, 33,
                    [
                        ("tourism", "viewpoint"), ("name", "Точка \(i)"),
                        ("description", "Описание с видом номер \(i) на долину")
                    ]
                )
            )
        }
        let points = try scan(nodes: nodes)
        XCTAssertEqual(points.count, 12_000)
    }

    /// As in a damaged block.
    func testTagsOutsideTheStringsAreLeftOut() throws {
        var dense = ProtoWriter()
        dense.bytesField(PBFSchema.denseID, [2])
        dense.bytesField(PBFSchema.denseLat, [2])
        dense.bytesField(PBFSchema.denseLon, [2])
        // Key 99 with value 1, then key -1 with value 1.
        dense.bytesField(PBFSchema.denseKeysVals, [99, 1] + [UInt8](repeating: 0xFF, count: 4) + [0x0F, 1, 0])
        var block = ProtoWriter()
        block.message(PBFSchema.stringTable) { table in
            table.stringField(PBFSchema.stringEntry, "")
            table.stringField(PBFSchema.stringEntry, "description")
        }
        block.message(PBFSchema.primitiveGroup) { $0.bytesField(PBFSchema.groupDense, dense.bytes) }
        let source = directory.appendingPathComponent("damaged.osm.pbf")
        try FileTools.write(Data(PBFBytes.rawBlob(kind: PBFSchema.dataBlob, payload: block.bytes)), to: source)
        XCTAssertEqual(
            try PBFReader(url: source).readConcurrently { CollectedElements() }.map(\.nodes.count).reduce(0, +),
            1
        )
        XCTAssertThrowsError(
            try MakeGPI(sources: [source], destination: directory.appendingPathComponent("x.gpi")).run()
        ) {
            guard case .nothingToWrite = $0 as? GPITrouble else { return XCTFail("\($0)") }
        }
    }

    /// Fewer roles or ids than kinds.
    func testADamagedMultipolygonDoesNotTrap() throws {
        let words = ["", "type", "multipolygon", "tourism", "attraction", "description", "A place worth a long walk"]
        for (roles, ids) in [([], [2, 2]), ([0], [2, 2]), ([0, 0], []), ([0, 0], [2])] as [([UInt8], [UInt8])] {
            var block = ProtoWriter()
            block.message(PBFSchema.stringTable) { table in
                for word in words { table.stringField(PBFSchema.stringEntry, word) }
            }
            block.message(PBFSchema.primitiveGroup) { group in
                group.message(PBFSchema.groupRelations) { relation in
                    relation.varintField(PBFSchema.elementID, 1)
                    relation.bytesField(PBFSchema.elementKeys, [1, 3, 5])
                    relation.bytesField(PBFSchema.elementVals, [2, 4, 6])
                    relation.bytesField(PBFSchema.memberRoles, roles)
                    relation.bytesField(PBFSchema.memberIDs, ids)
                    relation.bytesField(PBFSchema.memberKinds, [1, 1])
                }
            }
            let source = directory.appendingPathComponent("\(roles.count)-\(ids.count).osm.pbf")
            try FileTools.write(Data(PBFBytes.rawBlob(kind: PBFSchema.dataBlob, payload: block.bytes)), to: source)
            XCTAssertThrowsError(
                try MakeGPI(sources: [source], destination: directory.appendingPathComponent("x.gpi")).run()
            ) {
                guard case .nothingToWrite = $0 as? GPITrouble else { return XCTFail("\($0)") }
            }
        }
    }

    func testAnUnknownCodePageIsRefusedBeforeAnythingIsRead() {
        var gpi = MakeGPI(
            sources: [URL(fileURLWithPath: "/nonexistent/extract.osm.pbf")],
            destination: URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("never.gpi")
        )
        gpi.codePage = 866
        XCTAssertThrowsError(try gpi.run()) { error in
            guard case GPITrouble.unknownCodePage("cp866") = error else {
                return XCTFail("\(error)")
            }
        }
    }

    /// In the scan, the ways of multipolygons, the places, and before the write.
    func testAStopInAnyPassWritesNothing() throws {
        let source = directory.appendingPathComponent("stop.osm.pbf"),
            out = directory.appendingPathComponent("stop.gpi")
        let writer = try PBFWriter(to: source)
        writer.nodes((1...4).map { PBFNode(id: $0, lat: Double($0 / 2), lon: Double($0 % 2), tags: []) })
        writer.ways([PBFWay(id: 9, refs: [1, 2, 3, 4, 1], tags: [])])
        let tags = [("type", "multipolygon"), ("tourism", "museum"), ("name", "A"), ("description", "B c d e f")]
        writer.relations([PBFRelation(id: 8, members: [.init(kind: 1, ref: 9, role: "outer")], tags: tags)])
        try writer.finish()
        var made = MakeGPI(sources: [source], destination: out)
        var asked = 0
        made.shouldStop = {
            asked += 1; return false
        }
        XCTAssertEqual(try made.run().written, 1)
        try FileManager.default.removeItem(at: out)
        let questions = asked
        for last in 0..<questions {
            var left = last
            made.shouldStop = {
                left -= 1; return left < 0
            }
            XCTAssertThrowsError(try made.run(), "\(last)") { XCTAssertTrue($0 is CancellationError) }
            XCTAssertFalse(FileTools.exists(out))
        }
        // The scan 4, the ways and the places 2 each, and the write.
        XCTAssertGreaterThanOrEqual(questions, 9)
    }
}

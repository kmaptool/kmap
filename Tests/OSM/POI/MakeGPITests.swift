import XCTest

@testable import kmap

/// Custom POI is the only Garmin format with a description field.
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

    // MARK: What is worth carrying

    func testADescriptionThatOnlyRepeatsTheNameIsNotWorthCarrying() {
        XCTAssertFalse(MakeGPI.worthCarrying("Родник Лесной", "Родник Лесной"))
        XCTAssertFalse(MakeGPI.worthCarrying("родник лесной", "Родник Лесной"))
    }

    func testAVeryShortDescriptionIsNotWorthCarrying() {
        // A single word under 12 characters.
        XCTAssertFalse(MakeGPI.worthCarrying("вода", ""))
        XCTAssertFalse(MakeGPI.worthCarrying("spring", "Woodland"))
        XCTAssertTrue(MakeGPI.worthCarrying("вода круглый год, чистая", "Родник"))
        // A phrase may be as short.
        XCTAssertTrue(MakeGPI.worthCarrying("Вино и рыба", "Ресторан"))
    }

    func testADescriptionSayingMoreThanTheNameIsCarried() {
        XCTAssertTrue(
            MakeGPI.worthCarrying(
                "Источник в буковом лесу, вода круглый год",
                "Родник"
            )
        )
    }

    func testADescriptionThatMerelyExtendsTheNameSlightlyIsNot() {
        // The name and less than 6 characters more.
        XCTAssertFalse(MakeGPI.worthCarrying("Родник Лесной.", "Родник Лесной"))
    }

    func testAnObjectWithNoNameStillCarriesItsDescription() {
        XCTAssertTrue(MakeGPI.worthCarrying("Заброшенная метеостанция", ""))
    }

    // MARK: What is left out

    func testExcludesAreReadAsExactPairsOrWholeKeys() {
        let parsed = MakeGPI.parse(["amenity=bench", "barrier=*", " shop=bakery , tourism=* "])
        XCTAssertEqual(parsed.exact, ["amenity=bench", "shop=bakery"])
        XCTAssertEqual(parsed.wildcard, ["barrier", "tourism"])
    }

    func testSomethingWithoutAnEqualsSignIsNotAnExclude() {
        let parsed = MakeGPI.parse(["nonsense", ""])
        XCTAssertTrue(parsed.exact.isEmpty)
        XCTAssertTrue(parsed.wildcard.isEmpty)
    }

    // MARK: Text encoding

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

    func testTheDeviceCodepagesAreKnownByName() {
        XCTAssertEqual(MakeGPI.codePage(named: "cp1250"), 1250)
        XCTAssertEqual(MakeGPI.codePage(named: "cp1251"), 1251)
        XCTAssertEqual(MakeGPI.codePage(named: "cp1253"), 1253)
        XCTAssertEqual(MakeGPI.codePage(named: "cp1254"), 1254)
        XCTAssertEqual(MakeGPI.codePage(named: "utf8"), CodePage.utf8)
        XCTAssertEqual(MakeGPI.codePage(named: "utf-8"), CodePage.utf8)
        // As in `--code-page`, and in capitals.
        XCTAssertEqual(MakeGPI.codePage(named: "1251"), 1251)
        XCTAssertEqual(MakeGPI.codePage(named: "CP1251"), 1251)
        XCTAssertEqual(MakeGPI.codePage(named: "cp1252"), 1252)
        // A page without a table is refused, not replaced by the western European one.
        XCTAssertNil(MakeGPI.codePage(named: "whatever"))
        XCTAssertNil(MakeGPI.codePage(named: "cp1255"))
    }

    func testACyrillicNameIsWrittenAsCyrillicBytesAndNotAsNothing() {
        let bytes = CodePage.encode("Серна", codePage: 1251, lossy: true)
        XCTAssertEqual(bytes, [0xD1, 0xE5, 0xF0, 0xED, 0xE0])
    }

    func testANameThePageCannotSpellBecomesQuestionMarksRatherThanDisappearing() {
        XCTAssertEqual(
            CodePage.encode("Серна", codePage: 1252, lossy: true),
            Array(repeating: 0x3F, count: 5)
        )
        XCTAssertNil(CodePage.encode("Серна", codePage: 1252, lossy: false))
    }

    // MARK: Reading an extract

    private func scan(
        nodes: [(id: Int64, lat: Double, lon: Double, tags: [(String, String)])],
        ways: [(id: Int64, refs: [Int64], tags: [(String, String)])] = [],
        relations: [PBFRelation] = [],
        exclude: [String] = [],
        prefer: String = "ru"
    ) throws -> [MakeGPI.Point] {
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

        var found = MakeGPI.Scan(prefer: prefer, exclude: MakeGPI.parse(exclude))
        var ranges: [ClosedRange<Int64>?] = []
        try PBFReader(url: url).readInOrder(make: {
            MakeGPI.Scan(prefer: prefer, exclude: MakeGPI.parse(exclude))
        }) { part in
            ranges.append(part.wayIDs)
            found.take(part)
            part.clear()
        }
        try found.addMultipolygons(urls: [url], blobWays: [ranges], shouldStop: { false })
        return try found.resolve(urls: [url], shouldStop: { false })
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
        var gpi = MakeGPI(sources: urls, destination: directory.appendingPathComponent("out.gpi"))
        gpi.codepage = "cp1251"
        let report = try gpi.run()
        XCTAssertEqual(report.written, 3, "the shared point once, the two others each")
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
        XCTAssertEqual(points[0].name, "Родник")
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
        XCTAssertEqual(points.first?.description, "Широкий вид на долину")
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

    /// The centre of its box is in the bay.
    func testACrescentIsCarriedInsideItself() {
        let crescent: [(lat: Double, lon: Double)] = [
            (0, 0), (0, 10), (10, 10), (10, 0), (8, 0), (8, 8), (2, 8), (2, 0), (0, 0)
        ]
        let inside = MakeGPI.pointInside(crescent)!
        XCTAssertFalse(inside.lat > 2 && inside.lat < 8 && inside.lon < 8, "\(inside) is in the bay")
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
        XCTAssertEqual(points.map(\.name), ["Музей"])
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
        XCTAssertEqual(points.map(\.name), ["Музей"])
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

    /// The hide list has plurals.
    func testAnUnnamedPointIsNamedInTheSingular() {
        XCTAssertEqual(MakeGPI.russianName(key: "man_made", value: "lighthouse"), "Маяк")
        XCTAssertEqual(MakeGPI.russianName(key: "leisure", value: "slipway"), "Спуск для лодок")
    }

    func testTheNameIsTakenInTheMapsLanguage() throws {
        let tags: [(String, String)] = [
            ("tourism", "viewpoint"), ("name", "Вид"), ("name:en", "View"),
            ("description", "Широкий вид на долину")
        ]
        XCTAssertEqual(try scan(nodes: [(1, 44.5, 33.5, tags)], prefer: "en").first?.name, "View")
        XCTAssertEqual(try scan(nodes: [(1, 44.5, 33.5, tags)], prefer: "ru").first?.name, "Вид")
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
        XCTAssertEqual(points.first?.name, "Колодец")
        // Kinds without a label on the map.
        XCTAssertEqual(MakeGPI.russianName(key: "natural", value: "spring"), "Родник")
        XCTAssertEqual(MakeGPI.russianName(key: "natural", value: "tree"), "Дерево")
        let english = try scan(
            nodes: [(1, 44.5, 33.5, [("man_made", "water_well"), ("description", "Старый колодец, вода солоноватая")])],
            prefer: "en"
        )
        XCTAssertEqual(english.first?.name, "water well")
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
            guard case .nothingToWrite = $0 as? MakeGPI.Trouble else { return XCTFail("\($0)") }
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
                guard case .nothingToWrite = $0 as? MakeGPI.Trouble else { return XCTFail("\($0)") }
            }
        }
    }

    func testAnUnknownCodePageIsRefusedBeforeAnythingIsRead() {
        var gpi = MakeGPI(
            source: URL(fileURLWithPath: "/nonexistent/extract.osm.pbf"),
            destination: URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("never.gpi")
        )
        gpi.codepage = "cp866"
        XCTAssertThrowsError(try gpi.run()) { error in
            guard case MakeGPI.Trouble.unknownCodePage("cp866") = error else {
                return XCTFail("\(error)")
            }
        }
    }

    /// A U 20 m wide, far from 0. The centre of its box is in the yard.
    func testASmallHouseFarFromZeroIsCarriedInsideItself() throws {
        let metre = 1 / 111_320.0
        let shape: [(Double, Double)] = [(0, 0), (0, 20), (20, 20), (20, 15), (5, 15), (5, 5), (20, 5), (20, 0), (0, 0)]
        for at in 0..<50 {
            let origin = (lat: 60 + Double(at) * 0.0137, lon: 100 + Double(at) * 0.0171)
            let ring = shape.map { (lat: origin.lat + $0.0 * metre, lon: origin.lon + $0.1 * metre) }
            let point = try XCTUnwrap(MakeGPI.pointInside(ring))
            let north = (point.lat - origin.lat) / metre, east = (point.lon - origin.lon) / metre
            XCTAssertTrue((0...20).contains(north) && (0...20).contains(east), "\(north) \(east)")
            XCTAssertFalse(north > 5 && east > 5 && east < 15, "in the yard: \(north) \(east)")
        }
    }

    /// The hole is of another outer ring, so there is no ground between its sides and this one.
    func testAHoleOutsideTheRingIsNoGround() throws {
        let c: [(lat: Double, lon: Double)] = [
            (0, 0), (0, 10), (2, 10), (2, 1), (8, 1), (8, 10), (10, 10), (10, 0), (0, 0)
        ]
        let hole: [(lat: Double, lon: Double)] = [(3, 13), (3, 18), (7, 18), (7, 13), (3, 13)]
        let point = try XCTUnwrap(MakeGPI.pointInside(c, holes: [hole]))
        XCTAssertTrue((0...1).contains(point.lon), "\(point)")
        let own: [(lat: Double, lon: Double)] = [(1, 1), (1, 9), (9, 9), (9, 1), (1, 1)]
        let square: [(lat: Double, lon: Double)] = [(0, 0), (0, 10), (10, 10), (10, 0), (0, 0)]
        let edge = try XCTUnwrap(MakeGPI.pointInside(square, holes: [own]))
        XCTAssertTrue(edge.lon < 1 || edge.lon > 9, "\(edge)")
    }

    /// Open rings lack a node in the extract. The widest stretch is the second one.
    func testAnOpenRingHasItsPointInside() throws {
        let triangle = try XCTUnwrap(MakeGPI.pointInside([(0, 0), (0, 9), (9, 0)]))
        XCTAssertEqual(triangle.lat, 3, accuracy: 1e-9)
        XCTAssertEqual(triangle.lon, 3, accuracy: 1e-9)
        let u: [(lat: Double, lon: Double)] = [(0, 0), (0, 20), (10, 20), (10, 14), (2, 14), (2, 2), (10, 2), (10, 0)]
        let point = try XCTUnwrap(MakeGPI.pointInside(u))
        XCTAssertTrue((14...20).contains(point.lon), "\(point)")
    }

    /// Asked at the start and for the blocks of each of the 3 passes, after the first one and before
    /// the write.
    func testAStopInAnyPassWritesNothing() throws {
        let source = directory.appendingPathComponent("stop.osm.pbf"),
            out = directory.appendingPathComponent("stop.gpi")
        let writer = try PBFWriter(to: source)
        writer.nodes((1...4).map { PBFNode(id: $0, lat: Double($0 / 2), lon: Double($0 % 2), tags: []) })
        writer.ways([PBFWay(id: 9, refs: [1, 2, 3, 4, 1], tags: [])])
        let tags = [("type", "multipolygon"), ("tourism", "museum"), ("name", "A"), ("description", "B c d e f")]
        writer.relations([PBFRelation(id: 8, members: [.init(kind: 1, ref: 9, role: "outer")], tags: tags)])
        try writer.finish()
        var made = MakeGPI(source: source, destination: out)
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
        let blocks = 3, between = 1, write = 1, start = 1
        let first = blocks + between, polygons = start + 1, places = start + 1
        XCTAssertGreaterThanOrEqual(questions, first + polygons + places + write)
    }
}

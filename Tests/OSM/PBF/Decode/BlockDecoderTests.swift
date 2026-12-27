import XCTest

@testable import kmap

final class BlockDecoderTests: BlockTestCase {
    func testPlainNodesAreRefusedNotLost() throws {
        var header = ProtoWriter()
        for feature in PBFSchema.requiredFeatures { header.stringField(PBFSchema.headerRequiredFeature, feature) }
        var block = ProtoWriter()
        block.message(PBFSchema.stringTable) { $0.stringField(PBFSchema.stringEntry, "") }
        block.message(PBFSchema.primitiveGroup) { group in
            group.message(PBFSchema.groupNodes) { node in
                node.varintField(PBFSchema.elementID, 1)
            }
        }
        let url = path("plain.osm.pbf")
        try FileTools.write(
            Data(
                PBFBytes.rawBlob(kind: "OSMHeader", payload: header.bytes)
                    + PBFBytes.rawBlob(kind: "OSMData", payload: block.bytes)
            ),
            to: url
        )
        var collected = CollectedElements()
        XCTAssertThrowsError(try PBFReader(url: url).read(into: &collected)) {
            guard case .plainNodes = $0 as? PBFError else { return XCTFail("\($0)") }
        }
    }

    /// A block of 2 ways with something between them, read by a sink for ways and by another one.
    private func assertRefused(_ what: String, _ block: [UInt8]) {
        func check(_ sink: some OSMSink) {
            var sink = sink, buffers = DecodeBuffers()
            XCTAssertThrowsError(
                try block.withUnsafeBytes { try BlockDecoder.decode($0, into: &sink, buffers: &buffers) },
                what
            ) {
                guard case .unreadableBlock = $0 as? PBFError else { return XCTFail("\(what): \($0)") }
            }
        }
        check(CollectedElements())
        check(SummitScan())
    }

    private func block(_ odd: (inout ProtoWriter) -> Void) -> [UInt8] {
        var block = ProtoWriter()
        block.message(PBFSchema.stringTable) { $0.stringField(PBFSchema.stringEntry, "") }
        block.message(PBFSchema.primitiveGroup) { group in
            for id in Int64(1)...2 {
                group.message(PBFSchema.groupWays) { $0.varintField(PBFSchema.elementID, id) }
                if id == 1 { odd(&group) }
            }
        }
        return block.bytes
    }

    func testDamageInAGroupIsRefused() {
        assertRefused("another wire type", block { $0.varintField(PBFSchema.groupWays, 1) })
        assertRefused("nodes of another wire type", block { $0.varintField(PBFSchema.groupNodes, 1) })
        for wire in [3, 4, 6, 7] { assertRefused("wire type \(wire)", block { $0.key(9, wire) }) }
        assertRefused(
            "a length past the end",
            block {
                $0.key(9, Wire.lengthDelimited); $0.varint(1 << 40)
            }
        )
    }

    func testDamageInABlockIsRefused() {
        for field in [PBFSchema.stringTable, PBFSchema.primitiveGroup] {
            var block = ProtoWriter()
            block.varintField(field, 5)
            assertRefused("field \(field) as a number", block.bytes)
        }
        var strings = ProtoWriter()
        strings.message(PBFSchema.stringTable) { $0.varintField(PBFSchema.stringEntry, 5) }
        assertRefused("a string as a number", strings.bytes)
    }

    func testDamageInAnElementIsRefusedByWhoeverWantsIt() {
        for part in [PBFSchema.groupDense, PBFSchema.groupWays, PBFSchema.groupRelations] {
            var block = ProtoWriter()
            block.message(PBFSchema.stringTable) { $0.stringField(PBFSchema.stringEntry, "") }
            block.message(PBFSchema.primitiveGroup) { $0.message(part) { $0.key(PBFSchema.elementID, 7) } }
            var sink = CollectedElements(), buffers = DecodeBuffers()
            XCTAssertThrowsError(
                try block.bytes.withUnsafeBytes { try BlockDecoder.decode($0, into: &sink, buffers: &buffers) }
            )
        }
    }

    func testRandomDamageNeverCrashesTheReader() throws {
        // Refused or read, but no trap.
        let url = path("small.osm.pbf")
        let writer = try PBFWriter(to: url)
        writer.header()
        for batch in 0..<6 {
            writer.nodes(
                (0..<300).map {
                    PBFNode(id: Int64(batch * 300 + $0 + 1), lat: 45, lon: 33, tags: [("b", "\(batch)")])
                }
            )
            writer.ways([PBFWay(id: Int64(batch + 1), refs: [1, 2, 3], tags: [("highway", "path")])])
        }
        try writer.finish()
        let whole = [UInt8](try Data(contentsOf: url))
        var random = SplitMix64(state: 20_260_930)
        var sink = CollectedElements()
        var buffers = DecodeBuffers()
        for _ in 0..<3000 {
            var bytes = whole
            for _ in 0...Int.random(in: 0...2, using: &random) {
                let at = Int.random(in: 0..<bytes.count, using: &random)
                switch Int.random(in: 0..<3, using: &random) {
                case 0: bytes[at] = UInt8.random(in: 0...255, using: &random)
                case 1: bytes.insert(UInt8.random(in: 0...255, using: &random), at: at)
                default: bytes.removeSubrange(at..<min(bytes.count, at + Int.random(in: 1...64, using: &random)))
                }
            }
            _ = try? bytes.withUnsafeBytes { file in
                try PBFBlobs.forEach(in: file) { _, kind, blob in
                    guard kind == PBFSchema.dataBlob else { return }
                    _ = try InflatedBlob(blob).withBytes {
                        try BlockDecoder.decode($0, into: &sink, buffers: &buffers)
                    }
                }
            }
            sink.nodes.removeAll(keepingCapacity: true)
            sink.ways.removeAll(keepingCapacity: true)
        }
    }

    func testAGranularityPastAnInt64DoesNotCrashTheReader() throws {
        let url = path("granularity.osm.pbf")
        var block = ProtoWriter()
        block.message(1) { $0.stringField(1, "") }
        block.key(17, Wire.varint)
        block.varint(UInt64.max)
        block.message(2) { group in
            group.message(2) { dense in
                var ids = ProtoWriter(); ids.zigzag(1)
                var lats = ProtoWriter(); lats.zigzag(1)
                var lons = ProtoWriter(); lons.zigzag(1)
                dense.bytesField(1, ids.bytes)
                dense.bytesField(8, lats.bytes)
                dense.bytesField(9, lons.bytes)
            }
        }
        var file = rawBlob(kind: "OSMHeader", payload: [])
        file += rawBlob(kind: "OSMData", payload: block.bytes)
        try write(file, to: url)
        let out = try read(url)
        XCTAssertEqual(out.nodes.map(\.id), [1])
    }

    func testAStringIndexPastTheTableReadsAsEmpty() throws {
        let url = path("badindex.osm.pbf")
        var file = rawBlob(kind: "OSMHeader", payload: [])
        file += rawBlob(
            kind: "OSMData",
            payload: blockWithDenseTags([50, 60, 0], strings: ["", "a"])
        )
        try write(file, to: url)
        let out = try read(url)
        XCTAssertEqual(out.nodes[0].tags.map(\.0), [""])
    }

    func testCoordinatesHonourGranularityAndOffset() throws {
        let url = path("granular.osm.pbf")
        var block = ProtoWriter()
        block.message(1) { $0.stringField(1, "") }
        block.varintField(17, 1000)  // granularity
        block.varintField(19, 1_000_000_000)  // lat offset, nanodegrees
        block.message(2) { group in
            group.message(2) { dense in
                var ids = ProtoWriter(); ids.zigzag(1)
                var lats = ProtoWriter(); lats.zigzag(44_000_000)
                var lons = ProtoWriter(); lons.zigzag(33_000_000)
                dense.bytesField(1, ids.bytes)
                dense.bytesField(8, lats.bytes)
                dense.bytesField(9, lons.bytes)
            }
        }
        var file = rawBlob(kind: "OSMHeader", payload: [])
        file += rawBlob(kind: "OSMData", payload: block.bytes)
        try write(file, to: url)

        let out = try read(url)
        XCTAssertEqual(out.nodes[0].lat, 45.0, accuracy: 1e-9)
        XCTAssertEqual(out.nodes[0].lon, 33.0, accuracy: 1e-9)
    }

    func testWaysKeepTheirRefsInOrder() {
        let b = decode(block(ways: [RawWay(id: 42, refs: [10, 11, 12, 500, 11])]))
        XCTAssertEqual(b.ways.rows.map(\.id), [42])
        XCTAssertEqual(Array(b.ways.refs[b.ways.refRange(at: 0)]), [10, 11, 12, 500, 11])
    }

    func testWayRefDeltasMayGoBackwards() {
        let b = decode(block(ways: [RawWay(id: 1, refs: [1000, 200, 1000])]))
        XCTAssertEqual(Array(b.ways.refs[b.ways.refRange(at: 0)]), [1000, 200, 1000])
    }

    func testWayTagsPairKeysWithValues() {
        let strings = ["", "highway", "track", "surface", "gravel"]
        let b = decode(
            block(
                strings: strings,
                ways: [RawWay(id: 7, refs: [1, 2], tags: [(1, 2), (3, 4)])]
            )
        )
        XCTAssertEqual(b.ways.pairs(at: 0).map(\.0), ["highway", "surface"])
        XCTAssertEqual(b.ways.pairs(at: 0).map(\.1), ["track", "gravel"])
    }

    func testAWayWithNoRefsIsStillReported() {
        let b = decode(block(ways: [RawWay(id: 9, refs: [])]))
        XCTAssertEqual(b.ways.rows.map(\.id), [9])
        XCTAssertEqual(Array(b.ways.refs[b.ways.refRange(at: 0)]), [])
    }

    func testTruncatedBytesAreRefused() {
        let full = block(
            strings: ["", "highway", "track"],
            nodes: [RawNode(id: 1, lat: 100, lon: 200, tags: [(1, 2)])],
            ways: [RawWay(id: 2, refs: [1, 2, 3], tags: [(1, 2)])],
            relations: 1
        )
        // Between 2 fields the end of a block does not show.
        var ends: Set<Int> = [0]
        full.withUnsafeBytes { bytes in
            var reader = ProtoReader(bytes)
            while let field = reader.nextField() {
                reader.skip(wire: field.wire)
                ends.insert(reader.index)
            }
        }
        for length in 0..<full.count where !ends.contains(length) {
            XCTAssertThrowsError(try decodeChecked(Array(full.prefix(length))), "prefix of \(length)")
        }
    }

    func testPlacesAreRoundedTowardsZero() throws {
        let nodes = [RawNode(id: 1, lat: -150, lon: 150, tags: []), RawNode(id: 2, lat: -99, lon: 250, tags: [])]
        try write(rawBlob(kind: "OSMData", payload: block(granularity: 1, nodes: nodes)), to: path())
        let read = try read(path()).nodes
        XCTAssertEqual(read.map { ($0.lat * 1e7).rounded() }, [-1, 0])
        XCTAssertEqual(read.map { ($0.lon * 1e7).rounded() }, [1, 2])
    }

    /// Protobuf allows a repeated number as 1 field, as several, or as a field per value.
    func testRepeatedNumbersAreReadInEveryForm() throws {
        func number(_ out: inout ProtoWriter, _ field: Int, _ raw: UInt64) {
            out.key(field, Wire.varint)
            out.varint(raw)
        }
        var payload = ProtoWriter()
        payload.message(PBFSchema.stringTable) { table in
            for text in ["", "highway", "path", "ref", "7"] { table.stringField(PBFSchema.stringEntry, text) }
        }
        payload.message(PBFSchema.primitiveGroup) { group in
            group.message(PBFSchema.groupDense) { dense in
                for _ in 0..<3 {
                    number(&dense, PBFSchema.denseID, Wire.zigzag(1))
                    number(&dense, PBFSchema.denseLat, Wire.zigzag(10_000_000))
                    number(&dense, PBFSchema.denseLon, Wire.zigzag(-10_000_000))
                }
                for value: UInt64 in [0, 3, 4, 0, 0] { number(&dense, PBFSchema.denseKeysVals, value) }
            }
            group.message(PBFSchema.groupWays) { way in
                way.varintField(PBFSchema.elementID, 5)
                for key: UInt64 in [1, 3] { number(&way, PBFSchema.elementKeys, key) }
                for value: UInt64 in [2, 4] { number(&way, PBFSchema.elementVals, value) }
                number(&way, PBFSchema.wayRefs, Wire.zigzag(100))
                number(&way, PBFSchema.wayRefs, Wire.zigzag(-1))
                way.bytesField(PBFSchema.wayRefs, packedZigzag([2, 3]))
                way.bytesField(PBFSchema.wayRefs, packedZigzag([-4]))
            }
            group.message(PBFSchema.groupRelations) { relation in
                relation.varintField(PBFSchema.elementID, 6)
                for (role, step, kind): (UInt64, Int64, UInt64) in [(2, 50, 1), (4, -8, 0)] {
                    number(&relation, PBFSchema.memberRoles, role)
                    number(&relation, PBFSchema.memberIDs, Wire.zigzag(step))
                    number(&relation, PBFSchema.memberKinds, kind)
                }
            }
        }
        try write(rawBlob(kind: "OSMData", payload: payload.bytes), to: path())
        let out = try read(path())
        XCTAssertEqual(out.nodes.map(\.id), [1, 2, 3])
        XCTAssertEqual(out.nodes.map { $0.lat.rounded() }, [1, 2, 3])
        XCTAssertEqual(out.nodes.map { $0.lon.rounded() }, [-1, -2, -3])
        XCTAssertEqual(out.nodes.map { $0.tags.map(\.1) }, [[], ["7"], []])
        XCTAssertEqual(out.ways.map(\.refs), [[100, 99, 101, 104, 100]])
        XCTAssertEqual(out.ways.first?.tags.map { "\($0.0)=\($0.1)" }, ["highway=path", "ref=7"])
        XCTAssertEqual(out.relations.first?.ids, [50, 42])
        XCTAssertEqual(out.relations.first?.roles, ["path", "7"])
        XCTAssertEqual(out.relations.first?.kinds, [1, 0])
    }

    /// The numbers of the format as bytes: the other tests take them from `PBFSchema`.
    func testABlockOfLiteralBytesIsRead() throws {
        // strings "", "k", "v", "r"
        let table: [UInt8] = [0x0A, 11, 0x0A, 0, 0x0A, 1, 0x6B, 0x0A, 1, 0x76, 0x0A, 1, 0x72]
        // way 5: k=v, refs 7 8
        let way: [UInt8] = [0x08, 5, 0x12, 1, 1, 0x1A, 1, 2, 0x42, 2, 14, 2]
        // relation 6: k=v, way 5 as "r"
        let relation: [UInt8] = [0x08, 6, 0x12, 1, 1, 0x1A, 1, 2, 0x42, 1, 3, 0x4A, 1, 10, 0x52, 1, 1]
        // node 7 at lat 100, lon 200, k=v
        let dense: [UInt8] = [0x0A, 1, 14, 0x42, 2, 0xC8, 1, 0x4A, 2, 0x90, 3, 0x52, 3, 1, 2, 0]
        func field(_ key: UInt8, _ body: [UInt8]) -> [UInt8] { [key, UInt8(body.count)] + body }
        let block =
            table + field(0x12, field(0x12, dense)) + field(0x12, field(0x1A, way)) + field(0x12, field(0x22, relation))
        try write(rawBlob(kind: "OSMData", payload: block), to: path())
        let found = try read(path())
        XCTAssertEqual(
            found.nodes.map { "\($0.id) \(Int(($0.lat * 1e7).rounded())) \(Int(($0.lon * 1e7).rounded())) \($0.tags)" },
            ["7 100 200 [(\"k\", \"v\")]"]
        )
        XCTAssertEqual(found.ways.map { "\($0.id) \($0.refs) \($0.tags)" }, ["5 [7, 8] [(\"k\", \"v\")]"])
        XCTAssertEqual(
            found.relations.map { "\($0.id) \($0.kinds) \($0.ids) \($0.roles) \($0.tags)" },
            ["6 [1] [5] [\"r\"] [(\"k\", \"v\")]"]
        )
    }
}

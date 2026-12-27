import XCTest

@testable import kmap

final class PBFHeaderTests: PBFTestCase {
    /// A history file would bring back every deleted object.
    func testAFileNeedingAnUnknownFeatureIsRefused() throws {
        func file(_ features: [String]) throws -> URL {
            var header = ProtoWriter()
            for feature in features { header.stringField(PBFSchema.headerRequiredFeature, feature) }
            let block = PBFBytes.mixedBlock(nodes: [(1, 44.5, 33.5)], ways: [])
            let url = path("\(features.count).osm.pbf")
            try FileTools.write(
                Data(
                    PBFBytes.rawBlob(kind: "OSMHeader", payload: header.bytes)
                        + PBFBytes.rawBlob(kind: "OSMData", payload: block)
                ),
                to: url
            )
            return url
        }
        var collected = CollectedElements()
        XCTAssertNoThrow(try PBFReader(url: file(PBFSchema.requiredFeatures)).read(into: &collected))
        XCTAssertEqual(collected.nodes.count, 1)
        XCTAssertThrowsError(
            try PBFReader(url: file(PBFSchema.requiredFeatures + ["HistoricalInformation"])).read(into: &collected)
        ) {
            guard case .unsupportedFeature("HistoricalInformation") = $0 as? PBFError else { return XCTFail("\($0)") }
        }
    }

    func testAHeaderWithoutABoxHasNone() throws {
        let url = path("nobbox.osm.pbf")
        let writer = try PBFWriter(to: url)
        writer.header()
        try writer.finish()
        XCTAssertNil(try PBFReader(url: url).headerBBox())
    }

    func testADamagedBoxIsNoBox() throws {
        for (corner, isWhole) in [(Wire.varint, true), (Wire.lengthDelimited, false)] {
            var header = ProtoWriter()
            header.message(PBFSchema.headerBBox) { box in
                box.key(PBFSchema.bboxLeft, corner)
                box.varint(2)
                box.bytesField(9, [1, 2, 3])
            }
            var blob = ProtoWriter()
            blob.bytesField(PBFSchema.blobRaw, header.bytes)
            XCTAssertEqual(try blob.bytes.withUnsafeBytes { try PBFHeader.box(in: $0) } != nil, isWhole)
        }
    }

    /// As on the wire, by field number.
    private func headerBBoxFields(of url: URL) throws -> [Int: Int64] {
        let data = try Data(contentsOf: url)
        var corners: [Int: Int64] = [:]
        try data.withUnsafeBytes { file in
            try PBFBlobs.forEach(in: file) { _, kind, blob in
                guard kind == PBFSchema.headerBlob else { return }
                try InflatedBlob(blob).withBytes { payload in
                    var block = ProtoReader(payload)
                    while let field = block.nextField() {
                        guard field.number == PBFSchema.headerBBox else {
                            block.skip(wire: field.wire)
                            continue
                        }
                        var box = ProtoReader(block.lengthDelimited())
                        while let corner = box.nextField() { corners[corner.number] = box.zigzag(wire: corner.wire) }
                    }
                }
            }
        }
        return corners
    }

    func testTheHeaderIsTheFirstBlobAndTheOnlyOne() throws {
        let url = path("header.osm.pbf")
        try roundTrip(
            { $0.nodes([PBFNode(id: 1, lat: 0, lon: 0, tags: [])]) },
            file: url
        )
        let kinds = try blobKinds(of: url)
        XCTAssertEqual(kinds.first, "OSMHeader")
        XCTAssertEqual(kinds.filter { $0 == "OSMHeader" }.count, 1)
    }

    func testABoundingBoxIsWrittenAsTheFileSaysItCovers() throws {
        let url = path("bbox.osm.pbf")
        let writer = try PBFWriter(to: url)
        writer.header(
            bbox: BBox(minLon: 32.1505, minLat: 44.1341, maxLon: 36.6835, maxLat: 46.2812)
        )
        writer.nodes([PBFNode(id: 1, lat: 45, lon: 33, tags: [])])
        try writer.finish()

        let box = try PBFReader(url: url).headerBBox()
        XCTAssertEqual(box?.minLat ?? 0, 44.1341, accuracy: 1e-9)
        XCTAssertEqual(box?.minLon ?? 0, 32.1505, accuracy: 1e-9)
        XCTAssertEqual(box?.maxLat ?? 0, 46.2812, accuracy: 1e-9)
        XCTAssertEqual(box?.maxLon ?? 0, 36.6835, accuracy: 1e-9)
    }

    func testABoundingBoxAcrossZeroAndTheEquatorSurvives() throws {
        let url = path("bbox0.osm.pbf")
        let writer = try PBFWriter(to: url)
        writer.header(bbox: BBox(minLon: -0.5, minLat: -1.5, maxLon: 0.5, maxLat: 1.5))
        try writer.finish()
        let box = try PBFReader(url: url).headerBBox()
        XCTAssertEqual(box?.minLat ?? 0, -1.5, accuracy: 1e-9)
        XCTAssertEqual(box?.minLon ?? 0, -0.5, accuracy: 1e-9)
        XCTAssertEqual(box?.maxLon ?? 0, 0.5, accuracy: 1e-9)
    }

    /// As in Africa. A missing corner reads as 0 too, so only the bytes can tell.
    func testABoundingBoxWithEdgesExactlyOnZeroKeepsEveryCorner() throws {
        let url = path("bbox-edge0.osm.pbf")
        let writer = try PBFWriter(to: url)
        writer.header(bbox: BBox(minLon: 0, minLat: 0, maxLon: 2.8125, maxLat: 2.8125))
        try writer.finish()
        let corners: [Int: Int64] = [
            PBFSchema.bboxLeft: 0, PBFSchema.bboxBottom: 0,
            PBFSchema.bboxRight: 2_812_500_000, PBFSchema.bboxTop: 2_812_500_000
        ]
        XCTAssertEqual(try headerBBoxFields(of: url), corners)
    }

    func testABoundingBoxWithEdgesExactlyOn180Survives() throws {
        for (west, east) in [(177.1875, 180.0), (-180.0, -177.1875), (-180.0, 180.0)] {
            let url = path("bbox180.osm.pbf")
            let writer = try PBFWriter(to: url)
            writer.header(bbox: BBox(minLon: west, minLat: -18, maxLon: east, maxLat: 0))
            try writer.finish()
            let box = try XCTUnwrap(PBFReader(url: url).headerBBox())
            XCTAssertEqual([box.minLat, box.minLon, box.maxLat, box.maxLon], [-18, west, 0, east])
        }
    }

    func testABoxWithItsSidesSwappedIsNone() throws {
        let writer = try PBFWriter(to: path())
        writer.header(bbox: BBox(minLon: 176, minLat: -20, maxLon: -178, maxLat: -10))
        try writer.finish()
        XCTAssertNil(try PBFReader(url: path()).headerBBox())
    }

    func testTheDataIsReadWithoutAReadableHeader() throws {
        let header = PBFBytes.blob(kind: PBFSchema.headerBlob) { $0.bytesField(PBFSchema.blobLz4, [1, 2, 3]) }
        let data = rawBlob(kind: PBFSchema.dataBlob, payload: PBFBytes.mixedBlock(nodes: [(1, 2, 3)], ways: []))
        try write(header + data, to: path())
        XCTAssertEqual(try read(path()).nodes.map(\.id), [1])
    }

    /// 1 byte short of a header is no header, and neither is a file of another kind.
    func testACutOrForeignFileHasNoHeader() throws {
        let writer = try PBFWriter(to: path())
        writer.header(bbox: BBox(minLon: 1, minLat: 1, maxLon: 2, maxLat: 2))
        try writer.finish()
        let whole = Array(try Data(contentsOf: path()))
        let foreign = [rawBlob(kind: PBFSchema.dataBlob, payload: [0x0A, 0]), Array("not an extract at all".utf8)]
        for (at, bytes) in ((0..<whole.count).map { Array(whole[..<$0]) } + foreign).enumerated() {
            let url = path("cut-\(at)")
            try write(bytes, to: url)
            XCTAssertNil(try PBFReader(url: url).headerBBox(), "\(at)")
            XCTAssertFalse(PBFReader(url: url).opensAsAnExtract(), "\(at)")
        }
        XCTAssertTrue(PBFReader(url: path()).opensAsAnExtract())
    }

    /// The numbers of the format as bytes: the other tests take them from `PBFSchema`.
    func testAWrittenHeaderHasTheBytesOfTheFormat() {
        func text(_ key: [UInt8], _ word: String) -> [UInt8] { key + [UInt8(word.utf8.count)] + Array(word.utf8) }
        // Left -1, right 2, top 3 and bottom -2 nanodegrees, zigzag.
        let box: [UInt8] = [0x0A, 8, 0x08, 1, 0x10, 4, 0x18, 6, 0x20, 3]
        XCTAssertEqual(
            PBFHeader.block(box: BBox(minLon: -1e-9, minLat: -2e-9, maxLon: 2e-9, maxLat: 3e-9)),
            box + text([0x22], "OsmSchema-V0.6") + text([0x22], "DenseNodes") + text([0x82, 0x01], "kmap")
        )
    }
}

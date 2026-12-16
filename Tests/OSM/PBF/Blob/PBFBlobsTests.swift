import XCTest

@testable import kmap

final class PBFBlobsTests: PBFTestCase {
    /// A download cut short, which is to be fetched again.
    func testAnEmptyFileIsRefused() throws {
        let url = path("empty.osm.pbf")
        try write([], to: url)
        XCTAssertThrowsError(try read(url))
    }

    /// The start of another blob, cut short.
    func testTrailingBytesAreRefused() throws {
        let url = path("trail.osm.pbf")
        try write(rawBlob(kind: "OSMHeader", payload: []) + [0, 0, 1], to: url)
        XCTAssertThrowsError(try read(url))
    }

    func testAFileCutOffMidBlobIsRefusedNotGuessedAt() throws {
        let url = path("cut.osm.pbf")
        var file = rawBlob(kind: "OSMHeader", payload: [])
        file += rawBlob(
            kind: "OSMData",
            payload: blockWithDenseTags([1, 2, 0], strings: ["", "a", "b"])
        )
        try write(Array(file.dropLast(20)), to: url)
        XCTAssertThrowsError(try read(url))
    }

    func testEveryTruncationOfARealFileEitherReadsOrThrows() throws {
        let source = path("full.osm.pbf")
        let writer = try PBFWriter(to: source)
        writer.header()
        writer.nodes(
            (1...500).map {
                PBFNode(id: Int64($0), lat: 45, lon: 33, tags: [("name", "n\($0)")])
            }
        )
        writer.ways([PBFWay(id: 1, refs: Array(1...500), tags: [])])
        try writer.finish()

        let whole = try Data(contentsOf: source)
        for cut in stride(from: 0, to: whole.count, by: max(1, whole.count / 20)) {
            let url = path("cut-\(cut).osm.pbf")
            try FileTools.write(whole.prefix(cut), to: url)
            _ = try? read(url)
        }
    }

    func testABlobHeaderLengthPastTheEndOfTheFileIsRefused() throws {
        let url = path("longheader.osm.pbf")
        try write([0x7F, 0xFF, 0xFF, 0xFF, 1, 2, 3], to: url)
        XCTAssertThrowsError(try read(url))
    }

    func testABlobSizePastAnyIntIsRefusedRatherThanOverflowing() throws {
        // Clamped to Int.max, and not to be added to.
        let url = path("hugesize.osm.pbf")
        var header = ProtoWriter()
        header.stringField(PBFSchema.blobHeaderKind, "OSMData")
        header.varintField(PBFSchema.blobHeaderSize, Int64(bitPattern: UInt64.max))
        try write(framed(header: header.bytes) + [0], to: url)
        XCTAssertThrowsError(try read(url))
        XCTAssertNil(try? PBFReader(url: url).headerBBox())
    }

    /// A file not written to its end may have zeros there, which read as blobs without a kind.
    func testZerosInPlaceOfBlobsAreRefused() throws {
        let whole = rawBlob(kind: "OSMData", payload: blockWithDenseTags([0], strings: [""]))
        for zeros in [4, 400] {
            try write(whole + [UInt8](repeating: 0, count: zeros), to: path())
            XCTAssertThrowsError(try read(path())) {
                guard case .truncated = $0 as? PBFError else { return XCTFail("\($0)") }
            }
        }
    }
}

import XCTest

@testable import kmap

final class BlobPayloadTests: PBFTestCase {
    func testARawBlobIsReadAsADeflatedOne() throws {
        let url = path("raw.osm.pbf")
        var file = rawBlob(kind: "OSMHeader", payload: [])
        file += rawBlob(
            kind: "OSMData",
            payload: blockWithDenseTags([1, 2, 0], strings: ["", "a", "b"])
        )
        try write(file, to: url)

        let out = try read(url)
        XCTAssertEqual(out.nodes.map(\.id), [1])
        XCTAssertEqual(out.nodes[0].tags.map(\.0), ["a"])
    }

    func testABlobOverTheSizeLimitIsRefused() throws {
        // It would be allocated.
        let url = path("huge.osm.pbf")
        let blob = PBFBytes.blob(kind: "OSMData") { blob in
            blob.varintField(2, 1 << 40)  // raw_size
            blob.bytesField(3, [0x78, 0x9C, 0x03, 0x00])  // an empty deflated stream
        }
        try write(blob, to: url)
        XCTAssertThrowsError(try read(url)) {
            guard case .oversized(1 << 40) = $0 as? PBFError else { return XCTFail("\($0)") }
        }
    }

    func testAnUnsupportedCompressionIsNamedInTheError() throws {
        for (field, name) in [(4, "lzma"), (5, "bzip2"), (6, "lz4"), (7, "zstd")] {
            let url = path("\(name).osm.pbf")
            let blob = PBFBytes.blob(kind: "OSMData") { blob in
                blob.varintField(2, 100)
                blob.bytesField(field, [1, 2, 3])
            }
            try write(blob, to: url)
            XCTAssertThrowsError(try read(url)) { error in
                XCTAssertTrue("\(error)".contains(name), "\(error)")
            }
        }
    }

    func testADeflatedFieldTooShortToHoldItsOwnHeaderIsRefused() throws {
        let url = path("stub.osm.pbf")
        let blob = PBFBytes.blob(kind: "OSMData") { blob in
            blob.varintField(2, 100)
            blob.bytesField(3, [0x78])  // 1 byte of a 2-byte header
        }
        try write(blob, to: url)
        XCTAssertThrowsError(try read(url)) {
            guard case .corrupt = $0 as? PBFError else { return XCTFail("\($0)") }
        }
    }

    /// It would be read as an empty block.
    func testARawBlobCutShortIsRefused() throws {
        for left in [0, 4] {
            let bytes: [UInt8] = [0x0A, 37] + [UInt8](repeating: 0, count: left)
            try bytes.withUnsafeBytes { blob in
                XCTAssertThrowsError(try BlobPayload(blob)) {
                    guard case .truncated = $0 as? PBFError else { return XCTFail("\($0)") }
                }
            }
        }
    }

    func testADamagedBlobHeaderIsNone() {
        // The kind is longer than the header.
        let bytes: [UInt8] = [0x18, 5, 0x0A, 9] + Array("OSMData".utf8)
        bytes.withUnsafeBytes { XCTAssertNil(BlobHeader($0)) }
    }

    func testABlobAtTheSizeLimitIsRead() throws {
        let plain = [UInt8](repeating: 7, count: PBFSchema.maxUncompressedBlob)
        let deflated = try XCTUnwrap(Deflate.deflate(plain))
        var blob = ProtoWriter()
        blob.varintField(PBFSchema.blobRawSize, Int64(plain.count))
        blob.bytesField(PBFSchema.blobDeflated, deflated)
        let size = try blob.bytes.withUnsafeBytes { try InflatedBlob($0).withBytes(\.count) }
        XCTAssertEqual(size, plain.count)
    }
}

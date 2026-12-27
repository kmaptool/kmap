import XCTest

@testable import kmap

/// Each blob is a word of the objects in it: n, w and r.
final class SortedBlobsTests: PBFTestCase {
    private let nodes = OSMParts.nodes, ways = OSMParts.ways, relations = OSMParts.relations

    private func blob(_ word: String, id: Int64) -> [UInt8] {
        rawBlob(
            kind: PBFSchema.dataBlob,
            payload: PBFBytes.mixedBlock(
                nodes: word.contains("n") ? [(id, 1, 1)] : [],
                ways: word.contains("w") ? [(id, [1, 2])] : [],
                relations: word.contains("r") ? [id] : []
            )
        )
    }

    private func file(_ words: [String], isSorted: Bool = true) throws -> PBFReader {
        var header = ProtoWriter()
        if isSorted { header.stringField(PBFSchema.headerOptionalFeature, PBFSchema.sortedFeature) }
        let url = path("\(UUID().uuidString).osm.pbf")
        let data = words.enumerated().flatMap { blob($1, id: Int64($0 + 1)) }
        try write(rawBlob(kind: PBFSchema.headerBlob, payload: header.bytes) + data, to: url)
        return PBFReader(url: url)
    }

    private func parts(_ words: [String]) throws -> [OSMParts]? {
        try Data(contentsOf: file(words).url).withUnsafeBytes { file in
            var sorted = SortedBlobs(try PBFBlobs.data(in: file))
            return try sorted.parts()
        }
    }

    func testThePartsAreFoundWhereverTheyStart() throws {
        for (n, w, r) in [(3, 2, 1), (1, 7, 2), (0, 3, 3), (4, 0, 2), (0, 0, 5), (5, 0, 0), (0, 4, 0), (0, 0, 0)] {
            let words =
                Array(repeating: "n", count: n) + Array(repeating: "w", count: w)
                + Array(repeating: "r", count: r)
            let wanted =
                Array(repeating: nodes, count: n) + Array(repeating: ways, count: w)
                + Array(repeating: relations, count: r)
            XCTAssertEqual(try parts(words), wanted, "\(words)")
        }
    }

    func testABlobMayHoldSeveralParts() throws {
        XCTAssertEqual(
            try parts(["n", "n", "nw", "w", "wr", "r"]),
            [nodes, nodes, [.nodes, .ways], ways, [.ways, .relations], relations]
        )
        XCTAssertEqual(try parts(["n", "nwr", "r"]), [nodes, .all, relations])
    }

    func testABlobWithoutObjectsTellsNothing() throws {
        XCTAssertNil(try parts(["n", "", "w"]))
    }

    /// The ids of the relations that a pass finds, and the numbers of the blobs that it reads.
    private func pass(_ reader: PBFReader) throws -> (relations: [Int64], blobs: [Int]) {
        var found: [Int64] = [], blobs: [Int] = []
        try reader.readNumbered(make: { RelationIDs() }) { part, blob in
            found += part.ids
            blobs.append(blob)
            part.ids = []
        }
        return (found, blobs)
    }

    func testTheFirstPassOverASortedFileSkipsTheOtherParts() throws {
        let words = ["n", "n", "n", "n", "w", "w", "r"]
        XCTAssertEqual(try pass(file(words)).blobs, [6])
        XCTAssertEqual(try pass(file(words)).relations, [7])
        XCTAssertEqual(try pass(file(words, isSorted: false)).blobs, Array(0...6))
        XCTAssertEqual(try pass(file(words, isSorted: false)).relations, [7])
    }

    func testAnUnsortedFileIsReadWhole() throws {
        XCTAssertEqual(try pass(file(["r", "w", "n", "r"], isSorted: false)).relations, [1, 4])
    }

    /// The relation of the second blob would be lost without a word.
    func testAFileThatIsNotInTheOrderItStatesIsRefused() throws {
        let words = ["n", "nr", "n", "n", "n", "w", "r"]
        let passes: [(PBFReader) throws -> Void] = [
            {
                var sink = BlockNodes(); try $0.read(into: &sink)
            },
            { try $0.readInOrder(make: { BlockNodes() }) { $0.clear() } },
            { _ = try $0.readConcurrently(make: { BlockNodes() }) }
        ]
        for pass in passes {
            XCTAssertThrowsError(try pass(file(words))) {
                guard case .unsorted = $0 as? PBFError else { return XCTFail("\($0)") }
            }
        }
        // Such a pass may run beside those that skip blobs by the order.
        XCTAssertThrowsError(try read(file(words).url), "a pass over all the parts")
    }

    func testADisorderMetInTheSearchIsRefused() throws {
        // The blob in the middle is of ways, and one after it of nodes.
        XCTAssertThrowsError(try parts(["n", "w", "r", "n", "n"])) {
            guard case .unsorted = $0 as? PBFError else { return XCTFail("\($0)") }
        }
    }

    func testTheOrderIsOfWholeBlobs() {
        XCTAssertTrue(SortedBlobs.areInOrder([]))
        XCTAssertTrue(SortedBlobs.areInOrder([nodes, [], [.nodes, .ways], ways, [.ways, .relations], [], relations]))
        XCTAssertFalse(SortedBlobs.areInOrder([ways, nodes]))
        XCTAssertFalse(SortedBlobs.areInOrder([[.nodes, .ways], [.nodes, .ways]]))
        XCTAssertFalse(SortedBlobs.areInOrder([relations, [], ways]))
    }

    /// The later passes do not search again, and skip the test for removed nodes.
    func testAFileFoundByItsOrderIsKnown() throws {
        let reader = try file(["n", "w", "r"])
        try Data(contentsOf: reader.url).withUnsafeBytes { file in
            let blobs = try PBFBlobs.data(in: file)
            XCTAssertFalse(BlobParts.isKnown(blobs, of: reader.url))
            _ = try pass(reader)
            XCTAssertTrue(BlobParts.isKnown(blobs, of: reader.url))
        }
    }

    /// 1 in each blob of ways.
    func testAnEmptyMessageOfNodesHoldsNone() throws {
        let block = PBFBytes.mixedBlock(nodes: [], ways: [(1, [1, 2])])
        var empty = ProtoWriter()
        empty.message(PBFSchema.primitiveGroup) { $0.bytesField(PBFSchema.groupDense, []) }
        var sink = PartsOnly(), buffers = DecodeBuffers()
        for bytes in [block + empty.bytes, empty.bytes + block] {
            let held = try bytes.withUnsafeBytes { try BlockDecoder.decode($0, into: &sink, buffers: &buffers) }
            XCTAssertEqual(held, .ways)
        }
    }

    func testADamagedBlobMetOnTheWayIsAnError() throws {
        let reader = try file(["n", "w", "r"])
        var bytes = [UInt8](try Data(contentsOf: reader.url))
        bytes += PBFBytes.blob(kind: PBFSchema.dataBlob) { $0.bytesField(PBFSchema.blobLz4, [1, 2, 3]) }
        try write(bytes, to: reader.url)
        XCTAssertThrowsError(try pass(reader))
    }
}

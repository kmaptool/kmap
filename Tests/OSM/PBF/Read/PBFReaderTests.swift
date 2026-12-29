import XCTest

@testable import kmap

final class PBFReaderTests: PBFTestCase {
    /// More than a batch, with tags of their own.
    private func manyBlocks() throws -> URL {
        let url = path("many.osm.pbf")
        let writer = try PBFWriter(to: url)
        writer.header()
        for batch in 0..<40 {
            writer.nodes(
                (0..<2000).map { i in
                    PBFNode(id: Int64(batch * 2000 + i + 1), lat: 45, lon: 33, tags: [("block", "\(batch)")])
                }
            )
        }
        try writer.finish()
        return url
    }

    private func threeBlobs() throws -> URL {
        let url = path("three.osm.pbf")
        var bytes: [UInt8] = []
        for _ in 0..<3 { bytes += rawBlob(kind: "OSMData", payload: blockWithDenseTags([0], strings: [""])) }
        try write(bytes, to: url)
        return url
    }

    private func blocks() throws -> URL {
        let url = path("blocks.osm.pbf")
        let writer = try PBFWriter(to: url)
        writer.header()
        for block in 0..<6 {
            writer.nodes([PBFNode(id: Int64(block + 1), lat: 1, lon: 1, tags: [])])
        }
        try writer.finish()
        return url
    }

    func testEveryElementOfAWrittenFileComesBack() throws {
        let url = path()
        let writer = try PBFWriter(to: url)
        writer.header()
        writer.nodes([
            PBFNode(id: 1, lat: 44.5, lon: 33.5, tags: [("barrier", "gate")]),
            PBFNode(id: 2, lat: 44.6, lon: 33.6, tags: [])
        ])
        writer.ways([PBFWay(id: 10, refs: [1, 2], tags: [("highway", "track")])])
        writer.relations([
            PBFRelation(
                id: 20,
                members: [.init(kind: 1, ref: 10, role: "outer")],
                tags: [("type", "multipolygon")]
            )
        ])
        try writer.finish()

        let out = try read(url)
        XCTAssertEqual(out.nodes.map(\.id), [1, 2])
        XCTAssertEqual(out.nodes[0].tags.map(\.1), ["gate"])
        XCTAssertEqual(out.ways.map(\.id), [10])
        XCTAssertEqual(out.ways[0].refs, [1, 2])
        XCTAssertEqual(out.relations.map(\.id), [20])
        XCTAssertEqual(out.relations[0].roles, ["outer"])
    }

    func testBlocksAreHandedOverInFileOrder() throws {
        let url = path("ordered.osm.pbf")
        let writer = try PBFWriter(to: url)
        writer.header()
        for batch in 0..<4 {
            writer.nodes(
                (0..<1000).map {
                    PBFNode(id: Int64(batch * 1000 + $0 + 1), lat: 0, lon: 0, tags: [])
                }
            )
        }
        try writer.finish()
        let out = try read(url)
        XCTAssertEqual(out.nodes.map(\.id), Array(1...4000))
    }

    func testManyBlocksSurviveTheWholeWayRound() throws {
        let out = try read(try manyBlocks())
        XCTAssertEqual(out.nodes.count, 80_000)
        XCTAssertEqual(out.nodes[0].tags.map(\.1), ["0"])
        XCTAssertEqual(out.nodes[79_999].tags.map(\.1), ["39"])
    }

    func testTheBoxIsMeasuredFromTheNodesWhereTheHeaderCarriesNone() throws {
        let url = path("measured.osm.pbf")
        let writer = try PBFWriter(to: url)
        writer.header()
        writer.nodes([
            PBFNode(id: 1, lat: 44.5, lon: 33.5, tags: []),
            PBFNode(id: 2, lat: 44.7, lon: 33.9, tags: []),
            PBFNode(id: 3, lat: 44.6, lon: 33.1, tags: [])
        ])
        writer.ways([PBFWay(id: 10, refs: [1, 2, 3], tags: [("highway", "track")])])
        try writer.finish()

        let box = try XCTUnwrap(try PBFReader(url: url).nodeBounds())
        XCTAssertEqual(box.minLat, 44.5, accuracy: 1e-6)
        XCTAssertEqual(box.maxLat, 44.7, accuracy: 1e-6)
        XCTAssertEqual(box.minLon, 33.1, accuracy: 1e-6)
        XCTAssertEqual(box.maxLon, 33.9, accuracy: 1e-6)
    }

    func testAFileWithNoNodesMeasuresNoBox() throws {
        let url = path("nonodes.osm.pbf")
        let writer = try PBFWriter(to: url)
        writer.header()
        try writer.finish()
        XCTAssertNil(try PBFReader(url: url).nodeBounds())
    }

    func testAReaderToldToStopReadsNothing() throws {
        let url = try threeBlobs()
        var reader = PBFReader(url: url)
        reader.shouldStop = { true }
        var collected = CollectedElements()
        XCTAssertThrowsError(try reader.read(into: &collected)) { XCTAssertTrue($0 is CancellationError) }
        XCTAssertTrue(collected.nodes.isEmpty, "nothing was decoded")
        XCTAssertThrowsError(try reader.readInOrder(make: { CollectedElements() }, apply: { _ in })) {
            XCTAssertTrue($0 is CancellationError)
        }
        XCTAssertThrowsError(try reader.readConcurrently(make: { CollectedElements() })) {
            XCTAssertTrue($0 is CancellationError)
        }
    }

    func testTheStopIsAskedBetweenBlobsNotOnceAtTheStart() throws {
        var asked = 0
        var reader = PBFReader(url: try shortBlocks("short.osm.pbf").url)
        reader.shouldStop = {
            asked += 1; return asked > 1
        }
        var collected = CollectedElements()
        XCTAssertThrowsError(try reader.read(into: &collected))
        XCTAssertEqual(asked, 2)
        XCTAssertFalse(collected.nodes.isEmpty)
        XCTAssertLessThan(collected.nodes.count + collected.ways.count, 120)
    }

    func testTheWorkersBetweenThemSeeEveryNodeOnce() throws {
        // The order is not fixed.
        let parts = try PBFReader(url: try manyBlocks()).readConcurrently(make: { CollectedElements() })
        XCTAssertEqual(parts.count, Workers.forReading)
        XCTAssertEqual(parts.flatMap(\.nodes).map(\.id).sorted(), Array(1...80_000))
    }

    func testAnApplyThatThrowsLeavesNothingRunning() throws {
        // The other threads must end before the file is unmapped. An error shows only under the
        // address sanitizer.
        let url = try manyBlocks()
        var applied = 0
        XCTAssertThrowsError(
            try PBFReader(url: url).readInOrder(make: { CollectedElements() }) { sink in
                applied += 1
                if applied == 3 { throw CancellationError() }
                sink.nodes.removeAll()
            }
        ) { XCTAssertTrue($0 is CancellationError) }
        XCTAssertEqual(applied, 3)
    }

    /// 120 blocks of 1 node or 1 way, and the numbers of their elements.
    private func shortBlocks(_ name: String, spoiled: Int? = nil) throws -> (url: URL, nodes: [Int64], ways: [Int64]) {
        var bytes: [UInt8] = [], nodes: [Int64] = [], ways: [Int64] = []
        for at in Int64(0)..<120 {
            let isNode = at % 3 != 0
            if isNode { nodes.append(at) } else { ways.append(at) }
            let block = PBFBytes.mixedBlock(nodes: isNode ? [(at, 1, 1)] : [], ways: isNode ? [] : [(at, [1, 2])])
            if spoiled == Int(at) {
                bytes += PBFBytes.blob(kind: PBFSchema.dataBlob) { $0.bytesField(PBFSchema.blobLz4, [1, 2, 3]) }
            } else {
                bytes += rawBlob(kind: PBFSchema.dataBlob, payload: block)
            }
        }
        try write(bytes, to: path(name))
        return (path(name), nodes, ways)
    }

    /// The elements of a pass by every reader.
    private func passes<Sink: OSMSink>(
        _ url: URL,
        _ make: @escaping () -> Sink,
        _ found: @escaping (Sink) -> [Int64]
    ) -> [Result<[Int64], Error>] {
        let reader = PBFReader(url: url)
        return [
            Result {
                var sink = make()
                try reader.read(into: &sink)
                return found(sink)
            },
            Result {
                var all: [Int64] = []
                try reader.readInOrder(make: make) { sink in
                    all += found(sink)
                    sink = make()
                }
                return all
            },
            Result { try reader.readConcurrently(make: make).flatMap(found).sorted() }
        ]
    }

    /// The first pass notes the parts of the blobs, and the next ones skip some.
    func testEveryPassOverAKnownFileFindsItsElements() throws {
        let file = try shortBlocks("known.osm.pbf")
        for _ in 0..<2 {
            for nodes in passes(file.url, { BlockNodes() }, { $0.ids }) { XCTAssertEqual(try nodes.get(), file.nodes) }
            for all in passes(file.url, { CollectedElements() }, { $0.ways.map(\.id) }) {
                XCTAssertEqual(try all.get(), file.ways)
            }
            XCTAssertNotNil(try PBFReader(url: file.url).nodeBounds())
        }
    }

    func testABlobThatCannotBeReadFailsEveryPassAndNothingIsKept() throws {
        let file = try shortBlocks("spoiled.osm.pbf", spoiled: 70)
        for _ in 0..<2 {
            for nodes in passes(file.url, { BlockNodes() }, { $0.ids }) {
                XCTAssertThrowsError(try nodes.get()) {
                    guard case .unsupportedCompression = $0 as? PBFError else { return XCTFail("\($0)") }
                }
            }
        }
        var applied: [Int64] = []
        XCTAssertThrowsError(
            try PBFReader(url: file.url).readInOrder(make: { BlockNodes() }) { block in
                applied += block.ids
                block.clear()
            }
        )
        XCTAssertEqual(applied, file.nodes.filter { $0 < 70 })
    }

    func testAStopInTheMiddleEndsEveryPassAndNothingIsKept() throws {
        let file = try shortBlocks("stopped.osm.pbf")
        func stops(_ read: (PBFReader) throws -> Void) {
            let asked = Counter()
            var reader = PBFReader(url: file.url)
            reader.shouldStop = { asked.takeNext() >= 1 }
            XCTAssertThrowsError(try read(reader)) { XCTAssertTrue($0 is CancellationError) }
        }
        stops { reader in
            var sink = BlockNodes()
            try reader.read(into: &sink)
        }
        stops { try $0.readInOrder(make: { BlockNodes() }) { $0.clear() } }
        stops { try $0.readInOrder(blobs: Set(0..<120), make: { BlockNodes() }) { $0.clear() } }
        stops { _ = try $0.readConcurrently(make: { BlockNodes() }) }
        for nodes in passes(file.url, { BlockNodes() }, { $0.ids }) { XCTAssertEqual(try nodes.get(), file.nodes) }
    }

    func testACancelledTaskStopsTheReadOnItsOwn() async throws {
        let url = try threeBlobs()
        let task = Task<Int, Error> {
            // Waits, so that the read starts in a cancelled task.
            while !Task.isCancelled { await Task.yield() }
            var collected = CollectedElements()
            try PBFReader(url: url).read(into: &collected)
            return collected.nodes.count
        }
        task.cancel()
        do {
            _ = try await task.value
            XCTFail("a cancelled task reads nothing")
        } catch {
            XCTAssertTrue(error is CancellationError)
        }
    }

    func testEveryPassReportsItsProgressByBlocks() throws {
        let url = try blocks()
        func heard(_ read: (inout PBFReader) throws -> Void) rethrows -> [Double] {
            let told = Locked<[Double]>([])
            var reader = PBFReader(url: url)
            reader.progress = ProgressReport { at in told.withLock { $0.append(at) } }
            try read(&reader)
            return told.withLock { $0 }
        }
        let plain = try heard { reader in
            var sink = CollectedElements()
            try reader.read(into: &sink)
        }
        let inOrder = try heard { reader in
            try reader.readInOrder(make: { CollectedElements() }) { $0 = CollectedElements() }
        }
        let concurrent = try heard { reader in
            _ = try reader.readConcurrently(make: { CollectedElements() })
        }
        for told in [plain, inOrder, concurrent] {
            XCTAssertFalse(told.isEmpty)
            XCTAssertTrue(told.allSatisfy { $0 > 0 && $0 <= 1 })
            XCTAssertEqual(told.max(), 1)
        }
        XCTAssertEqual(inOrder, inOrder.sorted())
        XCTAssertEqual(inOrder.count, 6)
    }

    func testAWholePassByEveryReaderMakesTheFileKnown() throws {
        let passes: [(PBFReader) throws -> Void] = [
            {
                var sink = BlockNodes(); try $0.read(into: &sink)
            },
            { try $0.readInOrder(make: { BlockNodes() }) { $0.clear() } },
            { _ = try $0.readConcurrently(make: { BlockNodes() }) }
        ]
        for (at, pass) in passes.enumerated() {
            let url = try shortBlocks("pass-\(at).osm.pbf").url
            try pass(PBFReader(url: url))
            try Data(contentsOf: url).withUnsafeBytes { file in
                XCTAssertTrue(BlobParts.isKnown(try PBFBlobs.data(in: file), of: url), "\(at)")
            }
        }
    }
}

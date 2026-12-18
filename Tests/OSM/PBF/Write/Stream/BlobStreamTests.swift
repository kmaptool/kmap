import XCTest

@testable import kmap

final class BlobStreamTests: PBFTestCase {
    private func names() throws -> [String] {
        try FileManager.default.contentsOfDirectory(atPath: folder.path).sorted()
    }

    /// Large batches take longer to compress than the small ones after them.
    func testTheBlobsAreInTheOrderTheyWereSubmitted() throws {
        let url = folder.appendingPathComponent("out.pbf")
        let stream = try BlobStream(to: url)
        for at in 0..<40 {
            let size = at.isMultiple(of: 3) ? 400_000 : 10
            stream.submit {
                [
                    .toCompress(
                        kind: PBFSchema.dataBlob,
                        payload: [UInt8(at)] + [UInt8](0..<250) + [UInt8](repeating: 7, count: size)
                    )
                ]
            }
        }
        XCTAssertFalse(stream.landed)
        XCTAssertFalse(FileTools.exists(url), "a half-written file is not at its place")
        try stream.finish()
        XCTAssertTrue(stream.landed)
        XCTAssertEqual(try names(), ["out.pbf"])
        var firsts: [UInt8] = []
        try Data(contentsOf: url).withUnsafeBytes { file in
            for blob in try PBFBlobs.data(in: file) {
                firsts.append(try InflatedBlob(blob).withBytes { $0[0] })
            }
        }
        XCTAssertEqual(firsts, Array(0..<40))
    }

    func testAFailedEndLeavesNoFile() throws {
        let place = folder.appendingPathComponent("gone")
        try FileManager.default.createDirectory(at: place, withIntermediateDirectories: true)
        do {
            let stream = try BlobStream(to: place.appendingPathComponent("out.pbf"))
            stream.submit { [.copied(header: [1, 2], blob: [3])] }
            // A folder in the place of the output.
            try FileManager.default.createDirectory(
                at: place.appendingPathComponent("out.pbf/x"),
                withIntermediateDirectories: true
            )
            XCTAssertThrowsError(try stream.finish())
            XCTAssertFalse(stream.landed)
        }
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: place.path), ["out.pbf"])
    }

    /// At once, not after its batches: the process may end right after a failure.
    func testAStreamLetGoTakesItsFileWithIt() throws {
        for _ in 0..<20 {
            do {
                let stream = try BlobStream(to: folder.appendingPathComponent("out.pbf"))
                for _ in 0..<6 {
                    stream.submit {
                        [.toCompress(kind: PBFSchema.dataBlob, payload: [UInt8](repeating: 7, count: 2_000_000))]
                    }
                }
            }
            XCTAssertEqual(try names(), [])
        }
    }

    /// The compressor declines an empty payload, among others.
    func testAPayloadThatIsNotCompressedIsWrittenRaw() throws {
        let url = folder.appendingPathComponent("out.pbf")
        let stream = try BlobStream(to: url)
        stream.submit { [.toCompress(kind: PBFSchema.dataBlob, payload: [])] }
        stream.submit { [.toCompress(kind: PBFSchema.dataBlob, payload: [1, 2, 3])] }
        try stream.finish()
        let sizes = try Data(contentsOf: url).withUnsafeBytes { file in
            try PBFBlobs.data(in: file).map { try InflatedBlob($0).withBytes(\.count) }
        }
        XCTAssertEqual(sizes, [0, 3])
    }

    #if !os(Windows)
    /// As on a full disk. The file is small, so the only write is the last one.
    func testAFailedLastWriteFailsTheStreamAndLeavesNoFile() throws {
        let stream = try BlobStream(to: path())
        stream.submit { [.copied(header: [1], blob: [2])] }
        let former = signal(SIGXFSZ, SIG_IGN)
        var limit = rlimit()
        #if canImport(Glibc)
        let fileSize = __rlimit_resource_t(RLIMIT_FSIZE.rawValue)
        #else
        let fileSize = RLIMIT_FSIZE
        #endif
        getrlimit(fileSize, &limit)
        let usual = limit
        limit.rlim_cur = 0
        setrlimit(fileSize, &limit)
        let end = Result { try stream.finish() }
        let plain = Result { try Data([1]).write(to: path("plain")) }
        limit = usual
        setrlimit(fileSize, &limit)
        signal(SIGXFSZ, former)
        if case .success = plain { throw XCTSkip("the limit of the file size is not kept here, as on WSL1") }
        XCTAssertThrowsError(try end.get())
        XCTAssertFalse(stream.landed)
    }
    #endif

    func testAPayloadIsCompressed() throws {
        let stream = try BlobStream(to: path())
        stream.submit { [.toCompress(kind: PBFSchema.dataBlob, payload: [UInt8](repeating: 7, count: 100_000))] }
        try stream.finish()
        XCTAssertLessThan(FileTools.size(of: path()), 1_000)
    }

    /// The end of the program removes the file of a stream under way, not a finished one.
    func testOnlyAnUnfinishedFileIsRemovedAtTheEnd() throws {
        let (during, after) = (UnfinishedFiles(), UnfinishedFiles())
        let cut = try BlobStream(to: folder.appendingPathComponent("cut.pbf"), unfinished: during)
        XCTAssertEqual(try names().count, 1)
        during.removeAll()
        XCTAssertEqual(try names(), [])
        let whole = try BlobStream(to: folder.appendingPathComponent("whole.pbf"), unfinished: after)
        try whole.finish()
        after.removeAll()
        XCTAssertEqual(try names(), ["whole.pbf"])
        withExtendedLifetime(cut) {}
    }
}

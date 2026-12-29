import XCTest

@testable import kmap

final class DEMTileListTests: XCTestCase {
    func testATileListIsStaleAfterAMonth() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        XCTAssertFalse(DEMTileList.isStale(modified: now.addingTimeInterval(-86400), now: now))
        XCTAssertFalse(DEMTileList.isStale(modified: now.addingTimeInterval(-29 * 86400), now: now))
        XCTAssertTrue(DEMTileList.isStale(modified: now.addingTimeInterval(-31 * 86400), now: now))
        XCTAssertTrue(DEMTileList.isStale(modified: nil, now: now))
        XCTAssertTrue(DEMTileList.isStale(modified: now.addingTimeInterval(3600), now: now), "dated ahead of the clock")
    }

    func testAFailedRefreshIsPutOffADay() throws {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("kmap-list-\(UUID().uuidString)")
        try FileTools.write(Data("x".utf8), to: file)
        defer { try? FileManager.default.removeItem(at: file) }
        let now = Date()
        DEMTileList.postpone(file, from: now)
        let modified = FileTools.modified(of: file)
        XCTAssertFalse(DEMTileList.isStale(modified: modified, now: now.addingTimeInterval(3600)))
        XCTAssertTrue(DEMTileList.isStale(modified: modified, now: now.addingTimeInterval(86400 + 60)))
    }

    /// Older versions of kmap kept it.
    func testAListKeptCutShortIsNoList() async throws {
        let source = ListTestSource(tileListURL: nil), kept = file(of: source)
        Folders.ensure(kept.deletingLastPathComponent())
        defer { FileTools.removeIfPresent(kept) }
        for (text, count) in [("N44E033\nN44E034\n", 2), ("N44E033\nN44E0", nil)] as [(String, Int?)] {
            try FileTools.write(text, to: kept)
            let cells = await DEMTileList(source: source).cells()
            XCTAssertEqual(cells?.count, count)
        }
    }

    #if !os(Windows)
    /// Otherwise each build of the day would wait for a server that is down.
    func testAnOldListServesWhereTheServerIsDown() async throws {
        let asked = Counter()
        let server = try LoopbackServer { _ in
            asked.increment()
            return .init(status: 500, headers: [("Content-Length", "0")])
        }
        defer { server.stop() }
        let source = ListTestSource(tileListURL: server.url("/list.txt")), list = DEMTileList(source: source)
        try keepOldList(of: source)
        for _ in 0..<2 {
            let cells = await list.cells()
            XCTAssertEqual(cells, [cell(44, 33)])
        }
        XCTAssertEqual(asked.value, 1)
    }

    /// The connection closes in the middle of the list, without an error.
    func testAListCutShortIsNoList() async throws {
        let server = try LoopbackServer { _ in
            .init(status: 200, headers: [], body: Data("N44E033\nN44E034\nN44E035\n".utf8), cut: 12)
        }
        defer { server.stop() }
        let new = ListTestSource(tileListURL: server.url("/list.txt"))
        let none = await DEMTileList(source: new).cells()
        XCTAssertNil(none)
        XCTAssertFalse(FileTools.exists(file(of: new)))
        let known = ListTestSource(tileListURL: server.url("/list.txt"))
        try keepOldList(of: known)
        let cells = await DEMTileList(source: known).cells()
        XCTAssertEqual(cells, [cell(44, 33)])
    }

    /// The next build requests it again.
    func testAStopDoesNotPutTheRefreshOff() async throws {
        let began = Gate<Void>()
        let server = try LoopbackServer { _ in
            began.open(())
            Thread.sleep(forTimeInterval: 1)
            return .init(status: 500, headers: [("Content-Length", "0")])
        }
        defer { server.stop() }
        let source = ListTestSource(tileListURL: server.url("/list.txt"))
        try keepOldList(of: source)
        let run = Task { await DEMTileList(source: source).cells() }
        while began.opened == nil { try await Task.sleep(nanoseconds: 1_000_000) }
        run.cancel()
        let cells = await run.value
        XCTAssertEqual(cells, [cell(44, 33)])
        XCTAssertTrue(DEMTileList.isStale(modified: FileTools.modified(of: file(of: source)), now: Date()))
    }

    private func keepOldList(of source: ListTestSource) throws {
        let file = file(of: source)
        Folders.ensure(file.deletingLastPathComponent())
        addTeardownBlock { FileTools.removeIfPresent(file) }
        try FileTools.write("N44E033\n", to: file)
        let old = Date(timeIntervalSince1970: 0)
        try FileManager.default.setAttributes([.modificationDate: old], ofItemAtPath: file.path)
    }
    #endif

    private func file(of source: ListTestSource) -> URL {
        Paths.cache.appendingPathComponent("dem-index/" + source.tileListCacheName)
    }
}

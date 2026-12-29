#if !os(Windows)
import XCTest

@testable import kmap

final class ViewfinderDownloadTests: ReliefTestCase {
    private let source = ViewfinderDEM.threeArcSeconds
    private let wanted = cell(44, 34)

    override func setUpWithError() throws {
        try super.setUpWithError()
        try XCTSkipIf(Archive.current == nil, "nothing here unpacks a zip")
    }

    private func tile(_ byte: UInt8) -> Data { Data(repeating: byte, count: source.grid.bytes) }

    /// Fetches N44E034 from an archive listed with it and N44E035.
    private func fetch(_ zip: Data) async throws -> (said: [String], index: ViewfinderIndex, archive: String) {
        let server = try LoopbackServer { .serving(zip, to: $0) }
        defer { server.stop() }
        let archive = server.url("/L36.zip").absoluteString, said = Locked<[String]>([]), record = ServerRecord()
        let index = ViewfinderIndex(entries: [archive: ["N44E034", "N44E035"]])
        Folders.ensure(Paths.hgtCache)
        var download = ViewfinderDownload(
            source: source,
            index: index,
            logger: Log(),
            server: record,
            runner: ProcessRunner()
        ) { line in said.withLock { $0.append(line) } }
        do {
            try await download.fetch(wanted) {}
        } catch let trouble as ViewfinderTrouble {
            said.withLock { $0.append("\(trouble)") }
        }
        XCTAssertTrue(record.hasAnswered(server.url("/")))
        return (said.withLock { $0 }, download.index, archive)
    }

    func testEveryTileOfTheArchiveIsKeptAndTheIndexHasThoseOnly() async throws {
        let zip = ZipFixture.archive([("L36/N44E034.hgt", tile(1)), ("L36/N45E034.hgt", tile(2))])
        let (said, index, archive) = try await fetch(zip)
        XCTAssertEqual(said, ["fetching L36.zip for N44E034"])
        XCTAssertTrue(source.has(wanted) && source.has(cell(45, 34)))
        XCTAssertEqual(index.entries, [archive: ["N44E034", "N45E034"]])
        XCTAssertEqual(ViewfinderIndex(contentsOf: source.indexFile)?.entries, index.entries)
        XCTAssertEqual(FolderListing.contents(of: source.cacheDirectory).count, 2, "nothing else is left")
    }

    func testATileTheArchiveLacksIsInNoArchive() async throws {
        let (said, index, archive) = try await fetch(ZipFixture.archive([("N44E035.hgt", tile(1))]))
        XCTAssertEqual(said.last, "N44E034 is not in any of the archives listed for this cell")
        XCTAssertEqual(index.entries, [archive: ["N44E035"]])
    }

    /// As sea, it would never be requested again.
    func testATileOfAnotherSizeIsNotSea() async throws {
        let zip = ZipFixture.archive([("N44E034.hgt", Data(count: 1000)), ("N44E035.hgt", tile(1))])
        let (said, index, archive) = try await fetch(zip)
        XCTAssertEqual(said.last, "N44E034 in the archive has the wrong size for a tile")
        XCTAssertFalse(ViewfinderTrouble.noTile(wanted).isSea || ViewfinderTrouble.noTile(wanted).isOfTheSource)
        XCTAssertEqual(index.entries, [archive: ["N44E034", "N44E035"]])
        XCTAssertTrue(source.has(cell(44, 35)))
    }

    /// It may have the cell, so the index stays, and the cell does not count as sea.
    func testAnArchiveUnpackedInPartIsNoAnswer() async throws {
        let zip = ZipFixture.archive([("N44E035.hgt", tile(1)), ("N44E034.hgt", tile(2))], broken: "N44E034.hgt")
        let (said, index, archive) = try await fetch(zip.prefix(source.grid.bytes + 1000))
        XCTAssertTrue(said.last?.hasPrefix("N44E034 could not be obtained from the archive") ?? false, "\(said)")
        XCTAssertEqual(index.entries, [archive: ["N44E034", "N44E035"]])
    }

    /// Otherwise every later build would use it as whole.
    func testATileThatFailsItsCheckIsNotKept() async throws {
        let files = ["L36/N44E034.hgt", "L36/N44E035.hgt", "L36/N45E034.hgt"].map { ($0, tile(1)) }
        let (said, index, archive) = try await fetch(ZipFixture.archive(files, broken: "L36/N44E034.hgt"))
        XCTAssertTrue(said.last?.hasPrefix("N44E034 could not be obtained from the archive") ?? false, "\(said)")
        XCTAssertEqual(
            FolderListing.contents(of: source.cacheDirectory).map(\.lastPathComponent).sorted(),
            ["N44E035.hgt", "N45E034.hgt"]
        )
        XCTAssertEqual(index.entries, [archive: ["N44E034", "N44E035"]])
    }

    /// For each of its cells.
    func testAnArchiveIsAskedForOnce() async throws {
        let damaged = ZipFixture.archive([("N44E034.hgt", tile(1))]).prefix(1000)
        for (body, isWhole) in [(ZipFixture.archive([("N10E010.hgt", tile(1))]), true), (damaged, false)] {
            let server = try LoopbackServer { .serving(Data(body), to: $0) }
            defer { server.stop() }
            FileTools.removeIfPresent(source.indexFile)
            var begun = 0, failures: [String] = []
            var download = ViewfinderDownload(
                source: source,
                index: ViewfinderIndex(entries: [server.url("/L36.zip").absoluteString: ["N44E034", "N44E035"]]),
                logger: Log(),
                server: ServerRecord(),
                runner: ProcessRunner()
            ) { _ in }
            for cell in [wanted, cell(44, 35), wanted] {
                do {
                    try await download.fetch(cell) { begun += 1 }
                    XCTFail("\(cell) is not in it")
                } catch let trouble as ViewfinderTrouble {
                    if case .unreachable = trouble { failures.append(cell.name) }
                }
            }
            XCTAssertEqual(begun, 1)
            XCTAssertEqual(failures, isWhole ? [] : ["N44E034", "N44E035", "N44E034"])
        }
    }

    /// It stays in the index for its tiles of a wrong size, and the server fails after it.
    func testAnArchiveLookedThroughIsNotAskedForAgain() async throws {
        let zip = ZipFixture.archive([("N44E034.hgt", Data(count: 10)), ("N44E035.hgt", Data(count: 10))])
        let server = try LoopbackServer { $0.path == "/L36.zip" ? .serving(zip, to: $0) : .init(status: 401) }
        addTeardownBlock { server.stop() }
        var begun = 0, isNoTile: [Bool] = []
        var download = ViewfinderDownload(
            source: source,
            index: ViewfinderIndex(entries: [
                server.url("/L36.zip").absoluteString: ["N44E034", "N44E035"],
                server.url("/L37.zip").absoluteString: ["N45E034"]
            ]),
            logger: Log(),
            server: ServerRecord(),
            runner: ProcessRunner()
        ) { _ in }
        for cell in [wanted, cell(44, 35), cell(45, 34), wanted] {
            do { try await download.fetch(cell) { begun += 1 } } catch let trouble as ViewfinderTrouble {
                if case .noTile = trouble { isNoTile.append(true) } else { isNoTile.append(false) }
            }
        }
        XCTAssertEqual(begun, 2)
        XCTAssertEqual(isNoTile, [true, true, false, true])
    }

    /// The server fails after it. 401 is of the client, for any file.
    func testAnArchiveRefusedStaysRefused() async throws {
        let server = try LoopbackServer { .init(status: $0.path == "/L36.zip" ? 404 : 401) }
        addTeardownBlock { server.stop() }
        var download = ViewfinderDownload(
            source: source,
            index: ViewfinderIndex(entries: [
                server.url("/L36.zip").absoluteString: ["N44E034"], server.url("/L37.zip").absoluteString: ["N44E035"]
            ]),
            logger: Log(),
            server: ServerRecord(),
            runner: ProcessRunner()
        ) { _ in }
        var isOfTheSource: [Bool] = []
        for cell in [wanted, cell(44, 35), wanted] {
            do { try await download.fetch(cell) {} } catch let trouble as ViewfinderTrouble {
                isOfTheSource.append(trouble.isOfTheSource)
            }
        }
        XCTAssertEqual(isOfTheSource, [false, true, false])
    }

    func testWithoutAnUnpackerNothingIsDownloaded() async throws {
        Archive.forget()
        _ = Archive.remembered { nil }
        defer { Archive.forget() }
        var download = ViewfinderDownload(
            source: source,
            index: ViewfinderIndex(entries: ["http://127.0.0.1:9/L36.zip": ["N44E034"]]),
            logger: Log(),
            server: ServerRecord(),
            runner: ProcessRunner()
        ) { _ in }
        do {
            try await download.fetch(wanted) { XCTFail("a download with nothing to unpack it") }
            XCTFail("no unpacker, and no failure")
        } catch {
            guard case ViewfinderTrouble.noUnpacker = error else { return XCTFail("\(error)") }
        }
    }

    /// Otherwise each build would download it again.
    func testAnArchiveWithoutATileIsRemembered() async throws {
        let (_, index, archive) = try await fetch(ZipFixture.archive([("readme.txt", Data("sea".utf8))]))
        XCTAssertEqual(index.entries, [archive: []])
        XCTAssertEqual(ViewfinderIndex(contentsOf: source.indexFile)?.entries, [archive: []])
    }

    func test2BuildsDownloadAnArchiveOnce() async throws {
        let zip = ZipFixture.archive([("N44E034.hgt", tile(1)), ("N44E035.hgt", tile(2))]), begun = Counter()
        let server = try LoopbackServer { .serving(zip, to: $0) }
        defer { server.stop() }
        let index = ViewfinderIndex(entries: [server.url("/L36.zip").absoluteString: ["N44E034", "N44E035"]])
        let source = source
        try await withThrowingTaskGroup(of: Void.self) { group in
            for wanted in cells("N44E034", "N44E035") {
                group.addTask {
                    var download = ViewfinderDownload(
                        source: source,
                        index: index,
                        logger: Log(),
                        server: ServerRecord(),
                        runner: ProcessRunner()
                    ) { _ in }
                    try await download.fetch(wanted) { begun.increment() }
                }
            }
            try await group.waitForAll()
        }
        XCTAssertEqual(begun.value, 1)
    }

    /// The name is a glob that does not match itself.
    func testTheGoodTilesOfAFolderInBracketsAreKept() async throws {
        let files = ["[L36]/N44E034.hgt", "[L36]/N44E035.hgt"].map { ($0, tile(1)) }
        _ = try await fetch(ZipFixture.archive(files, broken: "[L36]/N44E034.hgt"))
        XCTAssertEqual(FolderListing.contents(of: source.cacheDirectory).map(\.lastPathComponent), ["N44E035.hgt"])
    }

    /// Another kmap was stopped with 1 of the 2 tiles moved in.
    func testAnArchiveNotLookedThroughHereIsAskedForByTheNextCell() async throws {
        let zip = ZipFixture.archive([("N44E034.hgt", tile(1)), ("N44E035.hgt", tile(2))]), begun = Counter()
        let server = try LoopbackServer { .serving(zip, to: $0) }
        defer { server.stop() }
        let index = ViewfinderIndex(entries: [server.url("/L36.zip").absoluteString: ["N44E034", "N44E035"]])
        Folders.ensure(source.cacheDirectory)
        var held: HeldLock? = try await Downloader(log: Log()).holdingDownload(
            of: source.cacheDirectory.appendingPathComponent("L36.zip")
        )
        let waits = Log(), source = source, wanted = cells("N44E034", "N44E035")
        let run = Task {
            var download = ViewfinderDownload(
                source: source,
                index: index,
                logger: waits,
                server: ServerRecord(),
                runner: ProcessRunner()
            ) {
                _ in
            }
            for cell in wanted { try await download.fetch(cell) { begun.increment() } }
        }
        try await eventually("the wait", within: 10) { !waits.snapshot().isEmpty }
        try FileTools.write(tile(1), to: source.cachedTile(wanted[0]))
        withExtendedLifetime(held) {}
        held = nil
        try await run.value
        XCTAssertEqual(begun.value, 1)
        XCTAssertTrue(wanted.allSatisfy(source.has))
    }

    /// Another kmap had the archive meanwhile, and the cell was not in it.
    func testTheIndexIsReadAgainAfterTheWait() async throws {
        let archive = "http://127.0.0.1:9/L36.zip", source = source, wanted = wanted
        Folders.ensure(source.cacheDirectory)
        let other = Downloader(log: Log())
        var held: HeldLock? = try await other.holdingDownload(
            of: source.cacheDirectory.appendingPathComponent("L36.zip")
        )
        let waits = Log(),
            run = Task { () -> String in
                var download = ViewfinderDownload(
                    source: source,
                    index: ViewfinderIndex(entries: [archive: ["N44E034"]]),
                    logger: waits,
                    server: ServerRecord(),
                    runner: ProcessRunner()
                ) { _ in }
                do { try await download.fetch(wanted) {} } catch { return "\(error)" }
                return ""
            }
        try await eventually("the wait", within: 10) { !waits.snapshot().isEmpty }
        try ViewfinderIndex(entries: [archive: ["N45E034"]]).save(for: source)
        withExtendedLifetime(held) {}
        held = nil
        let answer = await run.value
        XCTAssertEqual(answer, "N44E034 is not in any of the archives listed for this cell")
    }
}
#endif

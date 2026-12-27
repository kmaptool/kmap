import XCTest

@testable import kmap

final class DataPackFetchTests: XCTestCase {
    private var folder: URL!

    /// Large enough for a pack. Its checksum is not looked at.
    private static func whole(of byte: UInt8) -> Data {
        ZipFixture.archive([("x", Data(repeating: byte, count: 1_100_000))], broken: "x")
    }

    override func setUpWithError() throws {
        folder = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("packs-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: self.folder) }
    }

    /// `restamp` is what another kmap does while it holds the download.
    private func waitingOnAnother(restamp: (DataPack) throws -> Void) async throws {
        let pack = try self.pack(), file = pack.file
        CacheStamp(size: 2_000_000, lastModified: "Fri, 04 Sep 2026 12:27:24 GMT", md5: nil).write(besides: file)
        Paths.ensure(Paths.locks)
        var other = HeldLock(trying: DownloadLock.file(for: DataPackFetch.staging(for: file)))
        XCTAssertNotNil(other)

        let fetch = Task { try await DataPackFetch(pack: pack, downloader: Downloader(log: Log())).run() }
        try await Task.sleep(nanoseconds: 300_000_000)
        try restamp(pack)
        other = nil
        try await fetch.value
    }

    func testANewStampIsTheInstallItWaitedFor() async throws {
        try await waitingOnAnother { pack in
            CacheStamp(size: 2_000_000, lastModified: "Sat, 05 Sep 2026 08:00:00 GMT", md5: nil)
                .write(besides: pack.file)
        }
    }

    /// The time of the file still changes.
    func testTheSameStampWrittenAgainIsTooTheInstall() async throws {
        try await waitingOnAnother { pack in
            let stamp = CacheStamp.url(for: pack.file)
            let text = try Data(contentsOf: stamp)
            try FileTools.write(text, to: stamp)
            try FileManager.default.setAttributes(
                [.modificationDate: Date().addingTimeInterval(10)],
                ofItemAtPath: stamp.path
            )
        }
    }

    /// With no other kmap at work.
    func testAStampAheadOfTheClockIsNotTakenForAnotherInstall() async throws {
        let pack = try self.pack(), file = pack.file
        CacheStamp(size: 2_000_000, lastModified: nil, md5: nil).write(besides: file)
        try FileManager.default.setAttributes(
            [.modificationDate: Date().addingTimeInterval(3600)],
            ofItemAtPath: CacheStamp.url(for: file).path
        )
        do {
            try await DataPackFetch(pack: pack, downloader: Downloader(log: Log())).run()
            XCTFail("the pack was taken as fetched")
        } catch {}
    }

    /// Nothing is at the address, so a fetch would throw.
    func testAPackAlreadyBroughtMeanwhileIsNotFetchedAgain() async throws {
        let here = try pack()
        CacheStamp(size: 2_000_000, lastModified: "Mon, 05 Oct 2026 10:00:00 GMT", md5: nil).write(besides: here.file)
        try await DataPackFetch(pack: here, downloader: Downloader(log: Log())).run(
            lastModified: "Mon, 05 Oct 2026 10:00:00 GMT"
        )
        XCTAssertEqual(FileTools.size(of: here.file), 2_000_000)
    }

    #if !os(Windows)
    func testAPackBehindALinkIsReplacedWhereItIs() async throws {
        let disk = folder.appendingPathComponent("disk/pack.zip")
        Paths.ensure(disk.deletingLastPathComponent())
        try FileTools.write("old", to: disk)
        let link = folder.appendingPathComponent("pack.zip")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: disk)
        let server = try LoopbackServer { .serving(Self.whole(of: 7), to: $0) }
        addTeardownBlock { server.stop() }
        let pack = DataPack(id: .sea, url: server.url("/pack.zip"), file: link, what: "", withoutIt: "")

        try await DataPackFetch(pack: pack, downloader: Downloader(log: Log())).run()

        XCTAssertEqual(FileTools.type(of: link), .typeSymbolicLink)
        XCTAssertEqual(try Data(contentsOf: disk), Self.whole(of: 7))
        XCTAssertEqual(CacheStamp.read(besides: link)?.lastModified, LoopbackServer.Reply.modified)
    }

    /// 1 published since the check would else be news again.
    func testAPackIsStampedWithTheDateOfTheFileThatCame() async throws {
        let server = try LoopbackServer { .serving(Self.whole(of: 7), to: $0) }
        addTeardownBlock { server.stop() }
        let file = folder.appendingPathComponent("pack.zip")
        let pack = DataPack(id: .sea, url: server.url("/pack.zip"), file: file, what: "", withoutIt: "")
        try await DataPackFetch(pack: pack, downloader: Downloader(log: Log()))
            .run(lastModified: "Mon, 05 Oct 2026 10:00:00 GMT")
        XCTAssertEqual(CacheStamp.read(besides: file)?.lastModified, LoopbackServer.Reply.modified)
    }

    /// A kill between the pack and its stamp would leave the old one, and have it fetched again.
    func testTheStampOfTheOldPackGoesBeforeIt() async throws {
        let server = try LoopbackServer { .serving(Self.whole(of: 7), to: $0) }
        addTeardownBlock { server.stop() }
        let file = folder.appendingPathComponent("pack.zip")
        // Not to be replaced by a file.
        Paths.ensure(file.appendingPathComponent("folder"))
        CacheStamp(size: 1, lastModified: "Mon, 05 Oct 2026 10:00:00 GMT", md5: nil).write(besides: file)
        let pack = DataPack(id: .sea, url: server.url("/pack.zip"), file: file, what: "", withoutIt: "")
        do {
            try await DataPackFetch(pack: pack, downloader: Downloader(log: Log())).run(lastModified: "x")
            XCTFail("a folder is replaced")
        } catch {}
        XCTAssertNil(CacheStamp.read(besides: file))
    }

    func testAPageDoesNotTakeThePlaceOfAPack() async throws {
        let file = folder.appendingPathComponent("pack.zip")
        try FileTools.write(Self.whole(of: 1), to: file)
        let server = try LoopbackServer { .serving(Data("<html>login</html>".utf8), to: $0) }
        addTeardownBlock { server.stop() }
        let pack = DataPack(id: .sea, url: server.url("/pack.zip"), file: file, what: "", withoutIt: "")
        do {
            try await DataPackFetch(pack: pack, downloader: Downloader(log: Log())).run()
            XCTFail("the page is taken for a pack")
        } catch {
            guard case DownloadError.wrongKind = error else { return XCTFail("\(error)") }
        }
        XCTAssertEqual(try Data(contentsOf: file), Self.whole(of: 1))
        XCTAssertEqual(FileTools.contents(of: folder).map(\.lastPathComponent), ["pack.zip"])
    }

    /// The other disk may be gone.
    func testALinkToNothingIsReplacedByThePack() async throws {
        let link = folder.appendingPathComponent("pack.zip")
        try FileManager.default.createSymbolicLink(
            at: link,
            withDestinationURL: folder.appendingPathComponent("gone/pack.zip")
        )
        let server = try LoopbackServer { .serving(Self.whole(of: 7), to: $0) }
        addTeardownBlock { server.stop() }
        let pack = DataPack(id: .sea, url: server.url("/pack.zip"), file: link, what: "", withoutIt: "")
        try await DataPackFetch(pack: pack, downloader: Downloader(log: Log())).run()
        XCTAssertEqual(try Data(contentsOf: link), Self.whole(of: 7))
        XCTAssertEqual(FileTools.type(of: link), .typeRegular)
    }

    /// Of the size of a pack, as a page never is.
    func testAFileThatIsNoArchiveIsNoPack() async throws {
        let server = try LoopbackServer { .serving(Data(count: 2_000_000), to: $0) }
        addTeardownBlock { server.stop() }
        let file = folder.appendingPathComponent("pack.zip")
        let pack = DataPack(id: .sea, url: server.url("/pack.zip"), file: file, what: "", withoutIt: "")
        do {
            try await DataPackFetch(pack: pack, downloader: Downloader(log: Log())).run()
            XCTFail("it is taken for a pack")
        } catch {
            guard case DownloadError.wrongKind = error else { return XCTFail("\(error)") }
        }
        XCTAssertFalse(FileTools.exists(file))
    }
    #endif

    /// Nothing is at the address.
    private func pack() throws -> DataPack {
        let file = folder.appendingPathComponent("pack.zip")
        try FileTools.write(Data(repeating: 0, count: 2_000_000), to: file)
        return DataPack(
            id: .sea,
            url: URL(string: "https://example.invalid/pack.zip")!,
            file: file,
            what: "test pack",
            withoutIt: ""
        )
    }
}

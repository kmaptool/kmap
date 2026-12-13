import XCTest

@testable import kmap

final class DataPackTests: XCTestCase {
    private var folder: URL!

    override func setUpWithError() throws {
        folder = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("packs-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: self.folder) }
    }

    func testAStampThatMatchesTheServerIsTheEndOfIt() async throws {
        let pack = try self.pack()
        CacheStamp(size: 2_000_000, lastModified: "Fri, 04 Sep 2026 12:27:24 GMT", md5: nil)
            .write(besides: pack.file)
        let news = await pack.newer(
            probe: serving(
                size: 2_000_000,
                modified: "Fri, 04 Sep 2026 12:27:24 GMT"
            )
        )
        XCTAssertNil(news)
    }

    func testAServerOfferingSomethingElseIsNews() async throws {
        let pack = try self.pack()
        CacheStamp(size: 2_000_000, lastModified: "Mon, 17 Aug 2026 15:05:45 GMT", md5: nil)
            .write(besides: pack.file)
        let found = await pack.newer(
            probe: serving(size: 2_500_000, modified: "Fri, 04 Sep 2026 12:27:24 GMT")
        )
        let news = try XCTUnwrap(found)
        XCTAssertEqual(news.size, 2_500_000)
        XCTAssertEqual(news.published, DataPack.date(of: "Fri, 04 Sep 2026 12:27:24 GMT"))
    }

    /// The date of the file stands in.
    func testAPackWithNoStampIsJudgedByItsOwnDate() async throws {
        let downloaded = DataPack.date(of: "Sun, 30 Aug 2026 00:00:00 GMT")!
        let old = try pack(downloaded: downloaded)
        let older = await old.newer(
            probe: serving(
                size: 2_000_000,
                modified: "Fri, 21 Aug 2026 12:00:00 GMT"
            )
        )
        XCTAssertNil(older, "published before it was fetched — this is that pack")
        let newer = await old.newer(
            probe: serving(
                size: 2_000_000,
                modified: "Fri, 04 Sep 2026 12:00:00 GMT"
            )
        )
        XCTAssertNotNil(newer, "published after it was fetched — a newer one exists")
    }

    /// It is no reason to fetch 2 GB.
    func testASilentServerIsNotNews() async throws {
        let pack = try self.pack()
        let news = await pack.newer(probe: serving(size: 2_000_000, modified: nil))
        XCTAssertNil(news)
    }

    func testAnUnreachableServerIsNotNewsEither() async throws {
        let pack = try self.pack()
        struct Offline: Error {}
        let news = await pack.newer(probe: { _ in throw Offline() })
        XCTAssertNil(news)
    }

    func testAPackNobodyInstalledIsNotChecked() throws {
        let missing = DataPack(
            id: "test",
            url: URL(string: "https://example.invalid/pack.zip")!,
            file: folder.appendingPathComponent("absent.zip"),
            what: "test pack"
        )
        let asked = try blocking { () async -> Bool in
            var asked = false
            _ = await missing.newer(probe: { url in
                asked = true
                return Downloader.RemoteInfo(
                    finalURL: url,
                    size: 1,
                    acceptsRanges: false,
                    lastModified: nil
                )
            })
            return asked
        }
        XCTAssertFalse(asked, "an uninstalled pack is a choice, not an omission")
    }

    #if !os(Windows)
    func testAPackBehindALinkIsInstalled() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("pack-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let real = folder.appendingPathComponent("real.zip")
        _ = FileManager.default.createFile(atPath: real.path, contents: nil)
        let handle = try FileHandle(forWritingTo: real)
        try handle.truncate(atOffset: UInt64(DataPack.smallestPack) + 1)
        try handle.close()
        let link = folder.appendingPathComponent("sea-latest.zip")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: real)
        let pack = DataPack(id: "sea", url: DataPack.sea.url, file: link, what: "coastline data")
        XCTAssertTrue(pack.isInstalled)
    }
    #endif

    func testEveryBuildAsksEveryTimeAndNeverAsksNever() {
        let now = Date()
        XCTAssertFalse(
            ToolchainUpdates.everyBuild.stillGood(checked: now, now: now),
            "asked again even a second later"
        )
        XCTAssertTrue(
            ToolchainUpdates.never.stillGood(checked: nil, now: now),
            "never asked at all, so any answer still stands"
        )
    }

    func testAnIntervalHoldsUntilItHasPassed() {
        let now = Date()
        let cadence = ToolchainUpdates.monthly
        XCTAssertTrue(
            cadence.stillGood(
                checked: now.addingTimeInterval(-29 * 24 * 3600),
                now: now
            )
        )
        XCTAssertFalse(
            cadence.stillGood(
                checked: now.addingTimeInterval(-31 * 24 * 3600),
                now: now
            )
        )
        XCTAssertFalse(cadence.stillGood(checked: nil, now: now))
    }

    func testTheIntervalsAreTheOnesTheSettingOffers() {
        let day = 24.0 * 3600
        XCTAssertEqual(
            ToolchainUpdates.allCases.map(\.interval),
            [0, 7 * day, 30 * day, 182 * day, 365 * day, nil]
        )
        XCTAssertEqual(
            ToolchainUpdates.allCases.map(\.rawValue),
            ["everyBuild", "weekly", "monthly", "halfYear", "year", "never"]
        )
    }

    func testTheStoredSettingSurvivesAWriteAndReadsBackAsItself() throws {
        var settings = Settings.default
        XCTAssertEqual(settings.toolchainUpdates, .monthly, "the shipped cadence")
        settings.toolchainUpdates = .halfYear
        settings.dataChecked["sea"] = Date(timeIntervalSince1970: 1_000_000)
        let data = try JSONEncoder().encode(settings)
        let back = try JSONDecoder().decode(Settings.self, from: data)
        XCTAssertEqual(back.toolchainUpdates, .halfYear)
        XCTAssertEqual(back.dataChecked["sea"], Date(timeIntervalSince1970: 1_000_000))
    }

    func testAFileFromBeforeTheSettingReadsAsTheDefault() throws {
        let older = Data(#"{"outputDirectory":"/tmp","maxNodesPerTile":1200000}"#.utf8)
        let read = try XCTUnwrap(SettingsFile.decode(older)).settings
        XCTAssertEqual(read.toolchainUpdates, .monthly)
        XCTAssertTrue(read.dataChecked.isEmpty)
    }

    /// The address answers nothing, so a fetch would throw.
    func testAPackAlreadyBroughtMeanwhileIsNotFetchedAgain() async throws {
        let here = try pack()
        CacheStamp(size: 2_000_000, lastModified: "Mon, 05 Oct 2026 10:00:00 GMT", md5: nil).write(besides: here.file)
        try await here.fetch(using: Downloader(log: Log()), lastModified: "Mon, 05 Oct 2026 10:00:00 GMT")
        XCTAssertEqual(FileTools.size(of: here.file), 2_000_000)
    }

    private func pack(bytes: Int = 2_000_000, downloaded: Date = Date()) throws -> DataPack {
        let file = folder.appendingPathComponent("pack.zip")
        try FileTools.write(Data(repeating: 0, count: bytes), to: file)
        try FileManager.default.setAttributes(
            [.modificationDate: downloaded],
            ofItemAtPath: file.path
        )
        return DataPack(
            id: "test",
            url: URL(string: "https://example.invalid/pack.zip")!,
            file: file,
            what: "test pack"
        )
    }

    private func serving(size: Int64, modified: String?) -> (URL) async throws -> Downloader.RemoteInfo {
        { url in
            Downloader.RemoteInfo(
                finalURL: url,
                size: size,
                acceptsRanges: true,
                lastModified: modified
            )
        }
    }
}

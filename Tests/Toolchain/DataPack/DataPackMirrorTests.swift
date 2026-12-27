import XCTest

@testable import kmap

final class DataPackMirrorTests: XCTestCase {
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
        let news = try await DataPackMirror.news(
            of: pack,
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
        let found = try await DataPackMirror.news(
            of: pack,
            probe: serving(size: 2_500_000, modified: "Fri, 04 Sep 2026 12:27:24 GMT")
        )
        let news = try XCTUnwrap(found)
        XCTAssertEqual(news.size, 2_500_000)
        XCTAssertEqual(news.published, HTTPDate.date(of: "Fri, 04 Sep 2026 12:27:24 GMT"))
    }

    func testAPackWithNoStampIsJudgedByItsOwnDate() async throws {
        let downloaded = HTTPDate.date(of: "Sun, 30 Aug 2026 00:00:00 GMT")!
        let old = try pack(downloaded: downloaded)
        let older = try await DataPackMirror.news(
            of: old,
            probe: serving(
                size: 2_000_000,
                modified: "Fri, 21 Aug 2026 12:00:00 GMT"
            )
        )
        XCTAssertNil(older, "published before it was fetched — this is that pack")
        let same = try await DataPackMirror.news(
            of: old,
            probe: serving(size: 2_000_000, modified: "Sun, 30 Aug 2026 00:00:00 GMT")
        )
        XCTAssertNil(same, "its own date")
        let newer = try await DataPackMirror.news(
            of: old,
            probe: serving(
                size: 2_000_000,
                modified: "Fri, 04 Sep 2026 12:00:00 GMT"
            )
        )
        XCTAssertNotNil(newer, "published after it was fetched — a newer one exists")
    }

    func testASilentServerIsNotNews() async throws {
        let pack = try self.pack()
        let news = try await DataPackMirror.news(of: pack, probe: serving(size: 2_000_000, modified: nil))
        XCTAssertNil(news)
    }

    func testAnUnreachableServerIsAFailure() async throws {
        let pack = try self.pack()
        let news = try? await DataPackMirror.news(of: pack, probe: { _ in throw URLError(.cannotConnectToHost) })
        XCTAssertNil(news)
    }

    func testAPackNobodyInstalledIsNotChecked() throws {
        let missing = DataPack(
            id: .sea,
            url: URL(string: "https://example.invalid/pack.zip")!,
            file: folder.appendingPathComponent("absent.zip"),
            what: "test pack",
            withoutIt: ""
        )
        let asked = try blocking { () async -> Bool in
            var asked = false
            _ = try? await DataPackMirror.news(
                of: missing,
                probe: { url in
                    asked = true
                    return RemoteInfo(
                        finalURL: url,
                        size: 1,
                        ranges: RangeSupport.none,
                        lastModified: nil
                    )
                }
            )
            return asked
        }
        XCTAssertFalse(asked, "an uninstalled pack is a choice, not an omission")
    }

    private func pack(bytes: Int = 2_000_000, downloaded: Date = Date()) throws -> DataPack {
        let file = folder.appendingPathComponent("pack.zip")
        try FileTools.write(ZipFixture.whole(bytes: bytes), to: file)
        try FileManager.default.setAttributes(
            [.modificationDate: downloaded],
            ofItemAtPath: file.path
        )
        return DataPack(
            id: .sea,
            url: URL(string: "https://example.invalid/pack.zip")!,
            file: file,
            what: "test pack",
            withoutIt: ""
        )
    }

    private func serving(size: Int64, modified: String?) -> (URL) async throws -> RemoteInfo {
        { url in
            RemoteInfo(
                finalURL: url,
                size: size,
                ranges: .promised,
                lastModified: modified
            )
        }
    }

    #if !os(Windows)
    func testAPackBehindALinkIsComparedItself() async throws {
        let real = try pack(downloaded: try XCTUnwrap(HTTPDate.date(of: "Sun, 30 Aug 2026 00:00:00 GMT")))
        let link = folder.appendingPathComponent("link.zip")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: real.file)
        let linked = DataPack(id: .sea, url: real.url, file: link, what: "", withoutIt: "")
        let same = try await DataPackMirror.news(of: linked, probe: serving(size: 2_000_000, modified: nil))
        XCTAssertNil(same)
        let date = "Fri, 04 Sep 2026 12:00:00 GMT"
        let newer = try await DataPackMirror.news(of: linked, probe: serving(size: 2_000_000, modified: date))
        XCTAssertNotNil(newer)
    }
    #endif

    /// The date was not known at the install.
    func testAStampWithoutADateIsNoNewsByItself() async throws {
        let pack = try pack()
        CacheStamp(size: 2_000_000, lastModified: nil, md5: nil).write(besides: pack.file)
        let before = serving(size: 2_000_000, modified: "Fri, 04 Sep 2020 12:27:24 GMT")
        let news = try await DataPackMirror.news(of: pack, probe: before)
        XCTAssertNil(news)
        let silent = try await DataPackMirror.news(of: pack, probe: serving(size: 2_000_000, modified: nil))
        XCTAssertNil(silent)
    }
}

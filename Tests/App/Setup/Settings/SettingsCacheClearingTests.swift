import XCTest

@testable import kmap

@MainActor
final class SettingsCacheClearingTests: XCTestCase {
    func testAHeldBuildOrDownloadLockKeepsTheCache() async throws {
        let locks = FileManager.default.temporaryDirectory.appendingPathComponent("locks-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: locks, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: locks) }
        XCTAssertFalse(SettingsCacheClearing.isBuildOrDownloadRunning(in: locks))

        // No run holds them.
        for name in ["work-old.lock", "download-pbf-x.lock", "tools-in-use.lock"] {
            try FileTools.write("", to: locks.appendingPathComponent(name))
        }
        XCTAssertFalse(SettingsCacheClearing.isBuildOrDownloadRunning(in: locks))

        for name in ["work-old.lock", "download-pbf-x.lock"] {
            var held = HeldLock(trying: locks.appendingPathComponent(name))
            XCTAssertEqual(held?.isHeld, true)
            XCTAssertTrue(SettingsCacheClearing.isBuildOrDownloadRunning(in: locks), name)
            held = nil
            XCTAssertFalse(SettingsCacheClearing.isBuildOrDownloadRunning(in: locks), name)
        }
    }

    /// A recovery and a fetch of elevation hold no other lock.
    func testACacheHeldByAnyWorkIsInUse() async {
        Folders.ensure(Paths.locks)
        for field in [SettingsField.clearCache, .clearElevation] {
            var held = HeldLock(trying: CacheUseLock.file(elevation: field == .clearElevation), shared: true)
            XCTAssertEqual(held?.isHeld, true)
            XCTAssertTrue(SettingsCacheClearing(field: field).isInUse)
            held = nil
            XCTAssertFalse(SettingsCacheClearing(field: field).isInUse)
        }
    }

    /// Only its own folder, and not if work that uses it began after the question.
    func testOnlyTheChosenCacheIsClearedAndNotInUse() async throws {
        let tile = Paths.hgtCache.appendingPathComponent("COP3/N44E034.hgt")
        let extract = Paths.pbfCache.appendingPathComponent("zz-clear.osm.pbf")
        Folders.ensure(Paths.locks)
        let stamp = try stamp(extract)
        addTeardownBlock { for file in [tile, extract] { FileTools.removeIfPresent(file) } }
        for (field, own, other) in [(SettingsField.clearCache, extract, tile), (.clearElevation, tile, extract)] {
            for file in [tile, extract, stamp] {
                Folders.ensure(file.deletingLastPathComponent())
                try FileTools.write("x", to: file)
            }
            let cache = SettingsCacheClearing(field: field)
            XCTAssertNotNil(cache.question())
            var held = HeldLock(trying: CacheUseLock.file(elevation: field == .clearElevation), shared: true)
            XCTAssertEqual(held?.isHeld, true)
            XCTAssertFalse(cache.start { _ in XCTFail("cleared while in use") })
            held = nil

            let end = Locked("")
            XCTAssertTrue(cache.start { said in end.withLock { $0 = said } })
            XCTAssertTrue(cache.isUnderWay)
            await expectSettled { !end.withLock { $0 }.isEmpty }
            XCTAssertFalse(cache.isUnderWay)
            XCTAssertFalse(FileTools.exists(own))
            XCTAssertTrue(FileTools.exists(other))
        }
    }

    func testAClearIsAskedFirst() async throws {
        let extract = Paths.pbfCache.appendingPathComponent("zz-asked.osm.pbf")
        addTeardownBlock { FileTools.removeIfPresent(extract) }
        _ = try stamp(extract)
        try FileTools.write("x", to: extract)
        let ctx = ToolsFixture.context(with: []), screen = SettingsScreen()
        screen.list.selected = try XCTUnwrap(SettingsField.allCases.firstIndex(of: .clearCache))
        _ = screen.handle(.enter, ctx: ctx)
        XCTAssertNotNil(screen.clearing)
        _ = screen.handle(.esc, ctx: ctx)
        XCTAssertNil(screen.clearing)
        XCTAssertTrue(FileTools.exists(extract))
    }

    /// An extract is kmap's only with a stamp.
    private func stamp(_ extract: URL) throws -> URL {
        let stamp = extract.appendingPathExtension("stamp")
        addTeardownBlock { FileTools.removeIfPresent(stamp) }
        Folders.ensure(stamp.deletingLastPathComponent())
        try FileTools.write("x", to: stamp)
        return stamp
    }
}

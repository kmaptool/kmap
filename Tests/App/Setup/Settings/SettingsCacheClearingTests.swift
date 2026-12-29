import XCTest

@testable import kmap

@MainActor
final class SettingsCacheClearingTests: XCTestCase {
    func testAHeldBuildOrDownloadLockKeepsTheCache() async throws {
        let locks = FileManager.default.temporaryDirectory.appendingPathComponent("locks-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: locks, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: locks) }
        XCTAssertFalse(SettingsCacheClearing.buildOrDownloadRunning(in: locks))

        // No run holds them.
        for name in ["work-old.lock", "download-pbf-x.lock", "tools-in-use.lock"] {
            try FileTools.write("", to: locks.appendingPathComponent(name))
        }
        XCTAssertFalse(SettingsCacheClearing.buildOrDownloadRunning(in: locks))

        for name in ["work-old.lock", "download-pbf-x.lock"] {
            var held = HeldLock(trying: locks.appendingPathComponent(name))
            XCTAssertEqual(held?.isHeld, true)
            XCTAssertTrue(SettingsCacheClearing.buildOrDownloadRunning(in: locks), name)
            held = nil
            XCTAssertFalse(SettingsCacheClearing.buildOrDownloadRunning(in: locks), name)
        }
    }

    /// A recovery and a fetch of elevation hold no other lock.
    func testACacheHeldByAnyWorkIsInUse() async {
        Folders.ensure(Paths.locks)
        for elevation in [false, true] {
            var held = HeldLock(trying: CacheUseLock.file(elevation: elevation), shared: true)
            XCTAssertEqual(held?.isHeld, true)
            XCTAssertTrue(SettingsCacheClearing.isInUse(elevation: elevation))
            held = nil
            XCTAssertFalse(SettingsCacheClearing.isInUse(elevation: elevation))
        }
    }
}

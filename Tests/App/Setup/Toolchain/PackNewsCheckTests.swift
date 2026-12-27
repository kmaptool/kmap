import XCTest

@testable import kmap

@MainActor
final class PackNewsCheckTests: XCTestCase {
    private let found = DataPackNews(size: 5, lastModified: "new", published: nil)

    private func pack(_ id: ToolID) throws -> DataPack {
        let file = try scratchFolder().appendingPathComponent("\(id.rawValue).zip")
        try FileTools.write(ZipFixture.whole(bytes: 2_000_000), to: file)
        return DataPack(id: id, url: file, file: file, what: id.rawValue, withoutIt: "")
    }

    func testNewsAndASilentServerAreToldApart() async throws {
        let found = found
        let check = PackNewsCheck(packs: [try pack(.sea), try pack(.bounds)]) { pack in
            if pack.id == .sea { return found }
            throw URLError(.notConnectedToInternet)
        }
        XCTAssertFalse(check.isDone)
        check.refresh()
        await expectSettled { check.isDone }
        XCTAssertEqual(check.news, [.sea: found])
        XCTAssertEqual(check.unreached, [.bounds])
        check.forget(.sea)
        XCTAssertEqual(check.news, [:])
    }

    /// A pack may have changed after the running check read it.
    func testACheckAskedForMeanwhileFollows() async throws {
        let (asked, go) = (Locked(0), Locked(false))
        let check = PackNewsCheck(packs: [try pack(.sea)]) { _ in
            asked.withLock { $0 += 1 }
            while !go.withLock({ $0 }) { try await Task.sleep(nanoseconds: 2_000_000) }
            return nil
        }
        check.refresh()
        await expectSettled { asked.withLock { $0 } == 1 }
        check.refresh()
        check.refresh(force: true)
        go.withLock { $0 = true }
        await expectSettled { asked.withLock { $0 } == 2 }
        await expectSettled { check.isDone }
        check.refresh()
        try await Task.sleep(nanoseconds: 100_000_000)
        XCTAssertEqual(asked.withLock { $0 }, 2, "once is enough unless forced")
    }

    func testWhatIsInstalledAlreadyIsNoNews() async throws {
        let (found, pack) = (found, try pack(.sea))
        CacheStamp(size: 5, lastModified: "new", md5: nil).write(besides: pack.file)
        let check = PackNewsCheck(packs: [pack]) { _ in found }
        check.refresh()
        await expectSettled { check.isDone }
        XCTAssertEqual(check.news, [:])
    }

    func testAPackUpdatedByAnotherKmapIsNotFetchedAgain() async throws {
        let pack = try pack(.sea)
        XCTAssertFalse(found.isInstalled(as: pack))
        CacheStamp(size: 5, lastModified: "new", md5: nil).write(besides: pack.file)
        XCTAssertTrue(found.isInstalled(as: pack))
        XCTAssertFalse(DataPackNews(size: 5, lastModified: "newer", published: nil).isInstalled(as: pack))
        XCTAssertFalse(DataPackNews(size: 5, lastModified: nil, published: nil).isInstalled(as: pack))
    }
}

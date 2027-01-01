import XCTest

@testable import kmap

@MainActor
final class RegionIndexLoaderTests: XCTestCase {
    private let asked = Locked<[String]>([])

    private func forgetTheCopy() {
        let before = try? Data(contentsOf: Paths.indexCache)
        addTeardownBlock {
            FileTools.removeIfPresent(Paths.indexCache)
            if let before { try? FileTools.write(before, to: Paths.indexCache) }
        }
        Folders.ensure(Paths.cache)
        FileTools.removeIfPresent(Paths.indexCache)
    }

    /// - Parameter failures: the number of the whole indexes that do not come.
    private func loader(failures: Int = 0) throws -> RegionIndexLoader {
        let properties = ["id": "andorra", "name": "Andorra"]
        let listing = try JSONSerialization.data(withJSONObject: ["features": [["properties": properties]]])
        return RegionIndexLoader(RegionIndex()) { [asked] url, _ in
            let whole = asked.withLock {
                $0.append(url.lastPathComponent)
                return $0.filter { !$0.contains("nogeom") }.count
            }
            if !url.lastPathComponent.contains("nogeom"), whole <= failures { throw URLError(.timedOut) }
            return listing
        }
    }

    /// A 2nd download would bring the same.
    func testARefreshDuringADownloadIsThatDownload() async throws {
        forgetTheCopy()
        let loader = try loader()
        loader.loadIfNeeded()
        loader.loadIfNeeded(force: true)
        await expectSettled { loader.state == .ready }
        XCTAssertTrue(loader.isFromServer)
        XCTAssertEqual(asked.withLock { $0 }, ["index-v1-nogeom.json", "index-v1.json"])
        loader.loadIfNeeded(force: true)
        await expectSettled { self.asked.withLock { $0.count } == 3 && loader.state == .ready }
    }

    func testARefreshDuringAFailedDownloadIsAnotherOne() async throws {
        forgetTheCopy()
        let loader = try loader(failures: 1)
        loader.loadIfNeeded()
        loader.loadIfNeeded(force: true)
        await expectSettled { loader.state == .ready }
        XCTAssertTrue(loader.index.hasOutlines)
        XCTAssertEqual(asked.withLock { $0 }, ["index-v1-nogeom.json", "index-v1.json", "index-v1.json"])
    }

    func testTheNamesAreInUseAfterAFailure() async throws {
        forgetTheCopy()
        let loader = try loader(failures: 1)
        loader.loadIfNeeded()
        await expectSettled { if case .failed = loader.state { true } else { false } }
        XCTAssertNotNil(loader.index.region("andorra"))
        XCTAssertFalse(loader.index.hasOutlines)
        XCTAssertFalse(FileTools.exists(Paths.indexCache), "not a whole index")
    }
}

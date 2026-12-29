import XCTest

@testable import kmap

final class RegionIndexTests: XCTestCase {
    private func feature(
        id: String,
        name: String,
        parent: String? = nil,
        pbf: String? = nil,
        geometry: Any? = nil
    ) -> [String: Any] {
        var properties: [String: Any] = ["id": id, "name": name]
        if let parent { properties["parent"] = parent }
        if let pbf { properties["urls"] = ["pbf": pbf] }
        var out: [String: Any] = ["properties": properties]
        if let geometry {
            out["geometry"] = ["type": "Polygon", "coordinates": geometry]
        }
        return out
    }

    private func index(_ features: [[String: Any]]) throws -> RegionIndex {
        let data = try JSONSerialization.data(withJSONObject: ["features": features])
        let index = RegionIndex()
        try index.parse(data)
        return index
    }

    /// Without a request. A cache without an index, or with a page in its place, gives none.
    func testTheKeptIndexIsReadFromTheCacheAlone() throws {
        let before = try? Data(contentsOf: Paths.indexCache)
        addTeardownBlock {
            if let before {
                try? FileTools.write(before, to: Paths.indexCache)
            } else {
                FileTools.removeIfPresent(Paths.indexCache)
            }
        }
        Folders.ensure(Paths.indexCache.deletingLastPathComponent())
        let kept = try JSONSerialization.data(withJSONObject: ["features": [feature(id: "andorra", name: "Andorra")]])
        try FileTools.write(kept, to: Paths.indexCache)
        XCTAssertNotNil(RegionIndex.kept()?.region("andorra"))
        try FileTools.write(Data("<html>Sign in to the Wi-Fi</html>".utf8), to: Paths.indexCache)
        XCTAssertNil(RegionIndex.kept())
        FileTools.removeIfPresent(Paths.indexCache)
        XCTAssertNil(RegionIndex.kept())
    }

    /// A test run has no network.
    func testADamagedIndexDoesNotHideThatThereIsNoNetwork() async throws {
        let before = try? Data(contentsOf: Paths.indexCache)
        addTeardownBlock {
            FileTools.removeIfPresent(Paths.indexCache)
            if let before { try? FileTools.write(before, to: Paths.indexCache) }
        }
        Folders.ensure(Paths.indexCache.deletingLastPathComponent())
        try FileTools.write(Data(count: 5000), to: Paths.indexCache)
        do {
            _ = try await RegionIndex().load()
            XCTFail("a damaged index")
        } catch {
            guard case RegionIndexError.network = error else { return XCTFail("\(error)") }
        }
    }

    /// The page would hide the good copy for a week.
    func testAPageInTheIndexsPlaceIsNotKept() async throws {
        let before = try? Data(contentsOf: Paths.indexCache)
        addTeardownBlock {
            FileTools.removeIfPresent(Paths.indexCache)
            if let before { try? FileTools.write(before, to: Paths.indexCache) }
        }
        Folders.ensure(Paths.indexCache.deletingLastPathComponent())
        func listing(_ id: String) throws -> Data {
            try JSONSerialization.data(withJSONObject: ["features": [feature(id: id, name: id)]])
        }
        let kept = try listing("andorra"), newer = try listing("monaco"), index = RegionIndex()
        try FileTools.write(kept, to: Paths.indexCache)
        let isNew = try await index.load(forceRefresh: true) { _, _ in Data("<html>Sign in</html>".utf8) }
        XCTAssertFalse(isNew)
        XCTAssertNotNil(index.region("andorra"))
        XCTAssertEqual(try Data(contentsOf: Paths.indexCache), kept)
        let isNewer = try await index.load(forceRefresh: true) { _, _ in newer }
        XCTAssertTrue(isNewer)
        XCTAssertNotNil(index.region("monaco"))
        XCTAssertEqual(try Data(contentsOf: Paths.indexCache), newer)
        FileTools.removeIfPresent(Paths.indexCache)
        do {
            _ = try await index.load { _, _ in Data("<html>Sign in</html>".utf8) }
            XCTFail("a page")
        } catch {
            guard case RegionIndexError.malformed = error else { return XCTFail("\(error)") }
        }
    }

    func testAFailedParseLeavesTheOldIndexInPlace() throws {
        let parsed = try index([feature(id: "continent", name: "Continent")])
        XCTAssertThrowsError(try parsed.parse(Data("{}".utf8)))
        XCTAssertNotNil(parsed.region("continent"))
        XCTAssertEqual(parsed.rootIDs, ["continent"])
    }

    func testAStoppedLoadIsNoFailure() async throws {
        for stop in [CancellationError() as Error, URLError(.cancelled)] {
            let loading = Task {
                withUnsafeCurrentTask { $0?.cancel() }
                try await RegionIndex().load(forceRefresh: true) { _, _ in throw stop }
            }
            do {
                _ = try await loading.value
                XCTFail("\(stop)")
            } catch is CancellationError {}
        }
    }

    /// Of any age: without a network an old index is better than none.
    func testAnOldIndexIsUsedWithoutANetwork() async throws {
        let before = try? Data(contentsOf: Paths.indexCache)
        addTeardownBlock {
            FileTools.removeIfPresent(Paths.indexCache)
            if let before { try? FileTools.write(before, to: Paths.indexCache) }
        }
        Folders.ensure(Paths.indexCache.deletingLastPathComponent())
        let kept = try JSONSerialization.data(withJSONObject: ["features": [feature(id: "andorra", name: "Andorra")]])
        try FileTools.write(kept, to: Paths.indexCache)
        try FileDates.setModified(Paths.indexCache, to: Date(timeIntervalSinceNow: -30 * .day))
        let index = RegionIndex()
        let isNew = try await index.load { _, _ in throw URLError(.notConnectedToInternet) }
        XCTAssertFalse(isNew)
        XCTAssertNotNil(index.region("andorra"))
    }
}

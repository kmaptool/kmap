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

    private func listing(_ id: String) throws -> Data {
        try JSONSerialization.data(withJSONObject: ["features": [feature(id: id, name: id)]])
    }

    /// Without a copy on the disk, as in a first run. The one of the other tests is put back.
    private func forgetTheCopy() {
        let before = try? Data(contentsOf: Paths.indexCache)
        addTeardownBlock {
            FileTools.removeIfPresent(Paths.indexCache)
            if let before { try? FileTools.write(before, to: Paths.indexCache) }
        }
        Folders.ensure(Paths.indexCache.deletingLastPathComponent())
        FileTools.removeIfPresent(Paths.indexCache)
    }

    /// The whole index takes up to a minute, and its outlines are needed only later.
    func testAFirstRunHasTheNamesFirst() async throws {
        forgetTheCopy()
        let brief = try listing("andorra"), whole = try listing("monaco"), index = RegionIndex()
        let asked = Locked<[String]>([])
        let isNew = try await index.load(namesFirst: true) { url, _ in
            asked.withLock { $0.append(url.lastPathComponent) }
            if url.lastPathComponent.contains("nogeom") { return brief }
            XCTAssertNotNil(index.region("andorra"))
            XCTAssertFalse(index.hasOutlines)
            XCTAssertFalse(FileTools.exists(Paths.indexCache), "only the whole one is kept")
            return whole
        }
        XCTAssertTrue(isNew)
        XCTAssertEqual(asked.withLock { $0 }, ["index-v1-nogeom.json", "index-v1.json"])
        XCTAssertNotNil(index.region("monaco"))
        XCTAssertTrue(index.hasOutlines)
        XCTAssertEqual(try Data(contentsOf: Paths.indexCache), whole)
    }

    /// A part of an index is no index: the older copy stays, and the next load asks again.
    func testACutDownloadIsNotKept() async throws {
        forgetTheCopy()
        let whole = try listing("monaco"), old = try listing("andorra")
        for count in [0, 1, whole.count / 2, whole.count - 1] {
            FileTools.removeIfPresent(Paths.indexCache)
            _ = try? await RegionIndex().load { _, _ in whole.prefix(count) }
            XCTAssertFalse(FileTools.exists(Paths.indexCache), "\(count) bytes")
            try FileTools.write(old, to: Paths.indexCache)
            try FileDates.setModified(Paths.indexCache, to: Date(timeIntervalSinceNow: -30 * .day))
            let index = RegionIndex(), isNew = try await index.load { _, _ in whole.prefix(count) }
            XCTAssertFalse(isNew)
            XCTAssertNotNil(index.region("andorra"))
            XCTAssertEqual(try Data(contentsOf: Paths.indexCache), old, "\(count) bytes")
            XCTAssertNil(RegionIndexCache.freshContent(), "still old")
        }
    }

    /// A command waits for the whole index, and a copy of any age has the outlines.
    func testTheNamesAloneAreAskedForOnlyWithoutACopy() async throws {
        forgetTheCopy()
        let whole = try listing("monaco"), asked = Locked<[String]>([])
        func load(namesFirst: Bool) async throws {
            try await RegionIndex().load(namesFirst: namesFirst) { url, _ in
                asked.withLock { $0.append(url.lastPathComponent) }
                return whole
            }
        }
        try await load(namesFirst: false)
        try FileDates.setModified(Paths.indexCache, to: Date(timeIntervalSinceNow: -30 * .day))
        try await load(namesFirst: true)
        XCTAssertEqual(asked.withLock { $0 }, ["index-v1.json", "index-v1.json"])
    }

    func testAFailureOfTheNamesDoesNotStopTheLoad() async throws {
        forgetTheCopy()
        let whole = try listing("monaco")
        for answer in [nil, Data("<html>Sign in</html>".utf8)] {
            FileTools.removeIfPresent(Paths.indexCache)
            let index = RegionIndex()
            try await index.load(namesFirst: true) { url, _ in
                guard url.lastPathComponent.contains("nogeom") else { return whole }
                guard let answer else { throw URLError(.timedOut) }
                return answer
            }
            XCTAssertTrue(index.hasOutlines)
        }
    }

    /// Of 2 loads at once, as of the recovery of a style.
    func testTheNamesDoNotReplaceAWholeIndex() async throws {
        forgetTheCopy()
        let brief = try listing("andorra"), whole = try listing("monaco"), index = RegionIndex()
        do {
            try await index.load(namesFirst: true) { url, _ in
                guard url.lastPathComponent.contains("nogeom") else { throw URLError(.timedOut) }
                try index.parse(whole)
                return brief
            }
            XCTFail("no whole index has come")
        } catch {}
        XCTAssertNotNil(index.region("monaco"))
        XCTAssertTrue(index.hasOutlines)
    }

    /// The download may take a minute.
    func testAnOldIndexIsInUseWhileTheNewOneIsDownloaded() async throws {
        forgetTheCopy()
        try FileTools.write(try listing("andorra"), to: Paths.indexCache)
        try FileDates.setModified(Paths.indexCache, to: Date(timeIntervalSinceNow: -30 * .day))
        let newer = try listing("monaco"), index = RegionIndex(), revision = index.revision
        let isNew = try await index.load { _, _ in
            XCTAssertNotNil(index.region("andorra"))
            return newer
        }
        XCTAssertTrue(isNew)
        XCTAssertNil(index.region("andorra"))
        XCTAssertNotNil(index.region("monaco"))
        XCTAssertEqual(index.revision, revision + 2)
    }
}

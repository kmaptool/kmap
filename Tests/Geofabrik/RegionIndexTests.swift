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

    /// An array of [lon, lat] pairs.
    private func ring(_ points: [(Double, Double)]) -> [[Double]] {
        points.map { [$0.0, $0.1] }
    }

    private func index(_ features: [[String: Any]]) throws -> RegionIndex {
        let data = try JSONSerialization.data(withJSONObject: ["features": features])
        let index = RegionIndex()
        try index.parse(data)
        return index
    }

    private func box(
        _ minLon: Double,
        _ minLat: Double,
        _ maxLon: Double,
        _ maxLat: Double
    ) -> BBox {
        BBox(minLon: minLon, minLat: minLat, maxLon: maxLon, maxLat: maxLat)
    }

    // MARK: The shape of a region

    func testAPolygonBecomesOneBoxAroundIt() throws {
        let smallRegion = feature(
            id: "continent/small-region",
            name: "Small Region",
            parent: "continent",
            pbf: "https://download.geofabrik.de/continent/small-region-latest.osm.pbf",
            geometry: [
                ring([
                    (5.7, 49.4), (6.5, 49.4), (6.5, 50.2),
                    (5.7, 50.2), (5.7, 49.4)
                ])
            ]
        )
        let parsed = try index([feature(id: "continent", name: "Continent"), smallRegion])
        let region = try XCTUnwrap(parsed.region("continent/small-region"))
        XCTAssertEqual(region.boxes.count, 1)
        XCTAssertEqual(region.bbox, box(5.7, 49.4, 6.5, 50.2))
        XCTAssertEqual(region.demTileCount, 1 * 1 * 0 + box(5.7, 49.4, 6.5, 50.2).demTileCount)
    }

    func testAMultiPolygonKeepsABoxPerRing() throws {
        // A MultiPolygon has its rings 1 level deeper than a Polygon.
        let multi: [String: Any] = [
            "properties": ["id": "x/islands", "name": "Islands"],
            "geometry": [
                "type": "MultiPolygon",
                "coordinates": [
                    [ring([(0, 0), (1, 0), (1, 1), (0, 1), (0, 0)])],
                    [ring([(10, 10), (11, 10), (11, 11), (10, 11), (10, 10)])]
                ]
            ]
        ]
        let region = try XCTUnwrap(try index([multi]).region("x/islands"))
        XCTAssertEqual(region.boxes.count, 2)
        XCTAssertTrue(region.boxes.contains(box(0, 0, 1, 1)))
        XCTAssertTrue(region.boxes.contains(box(10, 10, 11, 11)))
        XCTAssertEqual(region.bbox, box(0, 0, 11, 11))
    }

    func testARegionReachingAcrossTheDateLineIsNotOneBoxRoundTheWorld() throws {
        // Rings on both sides of 180 deg: 1 box round them would span the globe.
        let antimeridian: [String: Any] = [
            "properties": ["id": "continent/antimeridian-region", "name": "Antimeridian Region"],
            "geometry": [
                "type": "MultiPolygon",
                "coordinates": [
                    [
                        ring([
                            (177, -19), (180, -19), (180, -16),
                            (177, -16), (177, -19)
                        ])
                    ],
                    [
                        ring([
                            (-180, -19), (-178, -19), (-178, -16),
                            (-180, -16), (-180, -19)
                        ])
                    ]
                ]
            ]
        ]
        let region = try XCTUnwrap(
            try index([antimeridian])
                .region("continent/antimeridian-region")
        )
        XCTAssertEqual(region.boxes.count, 2)
        XCTAssertEqual(region.demTileCount, 3 * 3 + 2 * 3)
        // The bbox still spans the globe, the count of ground does not.
        XCTAssertEqual(region.bbox, box(-180, -19, 180, -16))
        XCTAssertLessThan(region.demTileCount, region.bbox.demTileCount / 20)
    }

    func testAntarcticaStaysOneRectangleFromEdgeToEdge() throws {
        // 1 ring over all longitudes: a search for an empty stretch would take its middle for the
        // gap.
        let fullWidth = feature(
            id: "full-width-region",
            name: "Full Width Region",
            geometry: [
                ring([
                    (-180, -90), (180, -90), (180, -60),
                    (-180, -60), (-180, -90)
                ])
            ]
        )
        let region = try XCTUnwrap(try index([fullWidth]).region("full-width-region"))
        XCTAssertEqual(region.boxes.count, 1)
        XCTAssertEqual(region.boxes[0], box(-180, -90, 180, -60))
        XCTAssertGreaterThan(region.demTileCount, 0)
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
        Paths.ensure(Paths.indexCache.deletingLastPathComponent())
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
        Paths.ensure(Paths.indexCache.deletingLastPathComponent())
        try FileTools.write(Data(count: 5000), to: Paths.indexCache)
        do {
            _ = try await RegionIndex().load()
            XCTFail("a damaged index")
        } catch {
            guard case RegionIndex.LoadError.network = error else { return XCTFail("\(error)") }
        }
    }

    /// It would shadow the good copy for a week.
    func testAPageInTheIndexsPlaceIsNotKept() async throws {
        let before = try? Data(contentsOf: Paths.indexCache)
        addTeardownBlock {
            FileTools.removeIfPresent(Paths.indexCache)
            if let before { try? FileTools.write(before, to: Paths.indexCache) }
        }
        Paths.ensure(Paths.indexCache.deletingLastPathComponent())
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
    }

    func testAPointOffTheGlobeIsLeftOut() throws {
        let ring: [[Double]] = [[1, 42], [1e10, 42], [2, 42], [2, 91], [2, 43], [-181, 43], [1, 42]]
        var bad = feature(id: "bad", name: "Bad")
        bad["geometry"] = ["type": "Polygon", "coordinates": [ring]]
        let region = try XCTUnwrap(try index([bad]).region("bad"))
        XCTAssertEqual(region.boxes, [box(1, 42, 2, 43)])
        XCTAssertEqual(region.rings.first?.count, 4)
        bad["geometry"] = ["type": "Polygon", "coordinates": [[[180, -90], [-180, 90]]]]
        XCTAssertEqual(try index([bad]).region("bad")?.boxes, [box(-180, -90, 180, 90)], "its edges are on it")
    }

    func testTheKeptIndexIsFreshForAWeek() throws {
        let file = try scratchFolder().appendingPathComponent("index"), now = Date()
        XCTAssertFalse(RegionIndex.isFresh(file, now: now))
        try FileTools.write("x", to: file)
        for (age, isFresh) in [(1.0, true), (6 * .day, true), (8 * .day, false), (-.day, false)] {
            try FileDates.setModified(file, to: now.addingTimeInterval(-age))
            XCTAssertEqual(RegionIndex.isFresh(file, now: now), isFresh, "\(age)")
        }
    }

    /// As the page of a captive portal: the cached copy is used.
    func testAPageInTheIndexsPlaceFallsBackOnTheKeptCopy() throws {
        let kept = try JSONSerialization.data(withJSONObject: ["features": [feature(id: "andorra", name: "Andorra")]])
        let page = Data("<html>Sign in to the Wi-Fi</html>".utf8)
        let read = try RegionIndex.tables(from: page, fetched: true) { kept }
        XCTAssertTrue(read.stale)
        XCTAssertNotNil(read.tables.regions["andorra"])
        // Without a cached copy the failure names the index.
        XCTAssertThrowsError(try RegionIndex.tables(from: page, fetched: true) { nil }) {
            guard case RegionIndex.LoadError.malformed = $0 else { return XCTFail("\($0)") }
        }
    }

    func testARegionWithNoGeometryIsKeptWithNoCoverage() throws {
        // A grouping row has no outline. Without it its children would be lost.
        let region = try XCTUnwrap(
            try index([feature(id: "continent", name: "Continent")])
                .region("continent")
        )
        XCTAssertFalse(region.bbox.isValid)
        XCTAssertTrue(region.boxes.isEmpty)
        XCTAssertEqual(region.demTileCount, 0)
    }

    func testCoordinatesArrivingAsNSNumberAreReadTheSameAsDoubles() throws {
        // JSONSerialization gives whole numbers as NSNumber, not Double.
        let whole: [String: Any] = [
            "properties": ["id": "x/whole", "name": "Whole"],
            "geometry": [
                "type": "Polygon",
                "coordinates": [[[5, 49], [7, 49], [7, 51], [5, 51], [5, 49]]]
            ]
        ]
        let region = try XCTUnwrap(try index([whole]).region("x/whole"))
        XCTAssertEqual(region.bbox, box(5, 49, 7, 51))
    }

    // MARK: The tree

    func testChildrenHangOffTheirParentInNameOrder() throws {
        let parsed = try index([
            feature(id: "continent", name: "Continent"),
            feature(id: "continent/region-c", name: "Region C", parent: "continent"),
            feature(id: "continent/region-a", name: "Region A", parent: "continent"),
            feature(id: "continent/region-b", name: "Region B", parent: "continent")
        ])
        XCTAssertEqual(
            parsed.children(of: "continent").map(\.name),
            ["Region A", "Region B", "Region C"]
        )
        XCTAssertTrue(parsed.region("continent")!.hasChildren)
        XCTAssertFalse(parsed.region("continent/region-c")!.hasChildren)
        XCTAssertTrue(parsed.children(of: "continent/region-c").isEmpty)
    }

    func testTheRootsAreTheRegionsWithNoParentPresent() throws {
        // A row with a parent that is not in the file is a root.
        let parsed = try index([
            feature(id: "continent", name: "Continent"),
            feature(id: "island", name: "Island"),
            feature(id: "x/orphan", name: "Orphan", parent: "nowhere")
        ])
        XCTAssertEqual(parsed.children(of: nil).map(\.name), ["Continent", "Island", "Orphan"])
    }

    func testAncestryWalksUpAndCountsARegionAsItsOwnAncestor() throws {
        let parsed = try index([
            feature(id: "continent", name: "Continent"),
            feature(id: "continent/parent-region", name: "Parent Region", parent: "continent"),
            feature(
                id: "continent/parent-region/child-region",
                name: "Child Region",
                parent: "continent/parent-region"
            ),
            feature(id: "island", name: "Island")
        ])
        XCTAssertTrue(parsed.isAncestor("continent", of: "continent/parent-region/child-region"))
        XCTAssertTrue(
            parsed.isAncestor(
                "continent/parent-region",
                of: "continent/parent-region/child-region"
            )
        )
        XCTAssertTrue(parsed.isAncestor("continent/parent-region", of: "continent/parent-region"))
        XCTAssertFalse(parsed.isAncestor("island", of: "continent/parent-region"))
        XCTAssertFalse(parsed.isAncestor("continent/parent-region/child-region", of: "continent"))
    }

    func testAFileWhereEveryRegionHasAParentIsRefusedRatherThanWalkedForEver() throws {
        // 2 regions that are each other's parent leave no root.
        let data = try JSONSerialization.data(withJSONObject: [
            "features": [
                feature(id: "a", name: "A", parent: "b"),
                feature(id: "b", name: "B", parent: "a")
            ]
        ])
        XCTAssertThrowsError(try RegionIndex().parse(data))
    }

    func testTheAncestryWalkAndTheBreadcrumbAreBoundedWhateverTheTreeSays() throws {
        // A chain deeper than either walk's limit.
        var features: [[String: Any]] = [feature(id: "r0", name: "R0")]
        for depth in 1..<40 {
            features.append(
                feature(
                    id: "r\(depth)",
                    name: "R\(depth)",
                    parent: "r\(depth - 1)"
                )
            )
        }
        let parsed = try index(features)
        XCTAssertFalse(parsed.isAncestor("r0", of: "r39"))  // past the walk's limit
        XCTAssertTrue(parsed.isAncestor("r30", of: "r39"))
        XCTAssertFalse(parsed.breadcrumb("r39").isEmpty)
    }

    func testAHitOnTheIdIsRankedByWhereItSitsInTheIdNotInTheName() throws {
        // The offset is in the string that matched. Here the id is longer than the name, so its
        // offset would be past the end of the name.
        let parsed = try index([
            feature(
                id: "large-region/inland/child-region",
                name: "Child Region",
                pbf: "https://x/c.osm.pbf"
            ),
            feature(id: "in", name: "Inland", pbf: "https://x/in.osm.pbf")
        ])
        let hits = parsed.search("inland").map(\.name)
        XCTAssertEqual(hits, ["Inland", "Child Region"])
    }

    func testTheBreadcrumbReadsFromTheWorldDown() throws {
        let parsed = try index([
            feature(id: "continent", name: "Continent"),
            feature(id: "continent/parent-region", name: "Parent Region", parent: "continent"),
            feature(
                id: "continent/parent-region/child-region",
                name: "Child Region",
                parent: "continent/parent-region"
            )
        ])
        let trail = parsed.breadcrumb("continent/parent-region/child-region")
        XCTAssertTrue(trail.hasPrefix("World"), trail)
        XCTAssertTrue(trail.contains("Continent"), trail)
        XCTAssertTrue(trail.hasSuffix("Child Region"), trail)
        XCTAssertEqual(parsed.breadcrumb(nil), "World")
    }

    // MARK: Downloads

    func testTheChecksumSitsBesideTheExtractAndOnlyExistsWhenTheExtractDoes() throws {
        let parsed = try index([
            feature(
                id: "continent/small-region",
                name: "Small Region",
                pbf: "https://download.geofabrik.de/continent/small-region-latest.osm.pbf"
            ),
            feature(id: "continent", name: "Continent")
        ])
        XCTAssertEqual(
            parsed.region("continent/small-region")?.md5URL?.absoluteString,
            "https://download.geofabrik.de/continent/small-region-latest.osm.pbf.md5"
        )
        XCTAssertNil(parsed.region("continent")?.md5URL)
    }

    // MARK: Search

    func testSearchPrefersAPrefixThenAShortNameThenSomethingDownloadable() throws {
        let parsed = try index([
            feature(id: "continent/coastal", name: "Coastal", pbf: "https://x/coastal.osm.pbf"),
            feature(id: "x/upper-coastal", name: "Upper Coastal", pbf: "https://x/uc.osm.pbf"),
            feature(id: "x/coastal-region", name: "Coastal Region")  // no download
        ])
        let hits = parsed.search("coastal").map(\.name)
        XCTAssertEqual(hits.first, "Coastal")
        // The one without a download is last.
        XCTAssertEqual(hits.last, "Coastal Region")
        XCTAssertTrue(hits.contains("Upper Coastal"))
    }

    func testSearchIgnoresCaseAndSurroundingSpaceAndMatchesTheIdToo() throws {
        let parsed = try index([
            feature(
                id: "large-region/inland/child-region",
                name: "Child Region",
                pbf: "https://x/c.osm.pbf"
            )
        ])
        XCTAssertEqual(parsed.search("  CHILD REGION ").count, 1)
        XCTAssertEqual(parsed.search("inland").first?.name, "Child Region")  // by id
        XCTAssertTrue(parsed.search("").isEmpty)
        XCTAssertTrue(parsed.search("   ").isEmpty)
        XCTAssertTrue(parsed.search("nothing at all here").isEmpty)
    }

    // MARK: Refusing a file that is not the index

    func testAFileWithoutFeaturesIsRefused() throws {
        let index = RegionIndex()
        XCTAssertThrowsError(try index.parse(Data("{}".utf8)))
        XCTAssertThrowsError(try index.parse(Data("not json".utf8)))
        XCTAssertThrowsError(
            try index.parse(
                try JSONSerialization.data(withJSONObject: ["features": []])
            )
        )
    }

    func testARowWithoutAnIdOrNameIsSkippedRatherThanBreakingTheFile() throws {
        let parsed = try index([
            ["properties": ["name": "No id"]],
            ["properties": ["id": "x/no-name"]],
            feature(id: "continent", name: "Continent")
        ])
        XCTAssertEqual(parsed.regions.count, 1)
        XCTAssertNotNil(parsed.region("continent"))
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
}

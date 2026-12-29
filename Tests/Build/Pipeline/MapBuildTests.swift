#if !os(Windows)
import XCTest

@testable import kmap

final class MapBuildTests: WholeBuildTestCase {
    func testOnlyTheTileMkgmapNamesIsCutFiner() async throws {
        try mkgmap.on(.compile, "if once; then echo 'SEVERE (63000001.osm.pbf): RGN section is too big'; exit 1; fi")
        let build = context { $0.familyID = 6300 }
        _ = try await map(build).run([try extract()])
        XCTAssertEqual(mkgmap.runs(.compile).count, 2)
        XCTAssertEqual(tiles(build), 2)
        XCTAssertEqual(build.recipe.mapIDBase, 63_000_001)
        XCTAssertTrue(build.log.snapshot().contains { $0.text.hasPrefix("1 tile(s) held more detail") })
        XCTAssertEqual(build.board.status(of: .compile), .done)
    }

    func testWithNoTileNamedEveryOneTakesFewerNodes() async throws {
        try mkgmap.on(.compile, "if once; then echo 'RGN section is too big'; exit 1; fi")
        let build = context { $0.maxNodesPerTile = 1_600_000 }
        _ = try await map(build).run([try extract()])
        XCTAssertTrue(build.log.snapshot().contains { $0.text.contains("re-splitting at 800k nodes") })
    }

    func testAMapThatAlwaysOverflowsFailsInTheEnd() async throws {
        try mkgmap.on(.compile, "echo 'SEVERE (63000001.osm.pbf): RGN section is too big'; exit 1")
        let build = context { $0.familyID = 6300 }
        do {
            _ = try await map(build).run([try extract()])
            XCTFail("overflowed, and was built")
        } catch {
            guard case BuildError.tileTooDense = error else { return XCTFail("\(error)") }
        }
        XCTAssertLessThanOrEqual(mkgmap.runs(.compile).count, 9)
        XCTAssertGreaterThan(mkgmap.runs(.compile).count, 2)
    }

    func testTheReliefIsGivenToMkgmap() async throws {
        try plant("COP3", "N44E034", side: 1201) { _, _ in 100 }
        Folders.ensure(Paths.polyCache)
        let build = context {
            $0.demLayer = true
            $0.fixSummits = false
            $0.demSources = "copernicus3"
        }
        try FileTools.write(
            PolyFile.text(name: "x", rings: [[(34.2, 44.2), (34.8, 44.2), (34.8, 44.8)]]),
            to: Paths.polyCache.appendingPathComponent(Slug.of(build.recipe.region.id) + ".poly")
        )
        _ = try await map(build).run([try extract()])
        let run = try XCTUnwrap(mkgmap.runs(.compile).first)
        XCTAssertTrue(run.contains(" --dem="), run)
        XCTAssertTrue(run.contains(" --dem-poly="), run)
        XCTAssertTrue(
            run.contains(" --dem-dists=" + DEMSpacing.list(for: build.recipe.levels, oneArcSecond: false) + " "),
            run
        )
    }

    /// A cancelled task is not released from a wait for another.
    func testAStopReachesTheElevationToo() async throws {
        let chunks = GEDTM30.v12.chunks.directory
        let held = Locked<HeldLock?>(try await Downloader(log: Log()).holdingDownload(of: chunks))
        defer { held.withLock { $0 = nil } }
        let build = context {
            $0.contours = true
            $0.demSources = "gedtm1"
        }
        let mapBuild = map(build), input = try extract(), ended = Gate<Bool>()
        let run = Task {
            let failure = await Task { try await mapBuild.run([input]) }.result
            ended.open(true)
            return failure
        }
        try await eventually("the wait for the lock") {
            build.log.snapshot().contains {
                $0.text.hasSuffix("is being downloaded by another kmap process — on hold until it ends")
            }
        }
        build.control.cancel()
        try await eventually("the end of the elevation", within: 10) { ended.opened != nil }
        held.withLock { $0 = nil }
        _ = await run.value
    }

    /// mkgmap does not report a full disk on its last write.
    func testATileCutShortFailsTheBuild() async throws {
        try mkgmap.on(
            .compile,
            "while read -r k v; do [ \"$k\" = mapname: ] && head -c 900 \"$D/map.img\" > \"$OUT/$v.img\"; done < \"$AT\"; exit 0"
        )
        do {
            _ = try await map(context()).run([try extract()])
            XCTFail("took a tile cut short")
        } catch {
            guard case BuildError.cutShort = error else { return XCTFail("\(error)") }
        }
    }

    private func extract() throws -> URL {
        let url = folder.appendingPathComponent("in.osm.pbf")
        try FileTools.write(try extractBytes(), to: url)
        return url
    }

    private func tiles(_ build: BuildContext) -> Int {
        FolderListing.contents(of: build.recipe.workDirectory.appendingPathComponent("tiles"))
            .filter { $0.lastPathComponent.hasSuffix(".osm.pbf") }.count
    }

    private func map(_ build: BuildContext) -> MapBuild {
        MapBuild(build, elevation: ElevationRun(build))
    }
}
#endif

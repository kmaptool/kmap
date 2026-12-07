#if !os(Windows)
import XCTest

@testable import kmap

final class CardFilesTests: WholeBuildTestCase {
    func testEachPartIsAFileOfItsOwn() async throws {
        let build = context { $0.splitMode = .count(2) }, tiles = try compiled(build)
        let files = try await write(build, tiles)
        XCTAssertEqual(files.count, 2)
        XCTAssertTrue(files.allSatisfy { FileTools.exists($0) && $0.lastPathComponent == "gmapsupp.img" })
        XCTAssertEqual(mkgmap.runs(.card).count, 2)
        XCTAssertTrue(mkgmap.runs(.card)[0].contains(tiles[0].url.lastPathComponent))
        XCTAssertFalse(mkgmap.runs(.card)[0].contains(tiles[1].url.lastPathComponent))
    }

    func testTheOverviewGoesInWhole() async throws {
        let build = context(), tiles = try compiled(build, 1)
        let overview = tiles[0].url.deletingLastPathComponent()
            .appendingPathComponent("\(build.recipe.overviewMapID).img")
        try FileTools.copy(tiles[0].url, to: overview)
        _ = try await write(build, tiles)
        XCTAssertTrue(mkgmap.runs(.card)[0].contains(overview.lastPathComponent))
        try FileTools.write(Data("cut".utf8), to: overview)
        do {
            _ = try await write(build, tiles)
            XCTFail("packed half an overview")
        } catch {
            guard case BuildError.cutShort = error else { return XCTFail("\(error)") }
        }
    }

    /// mkgmap does not report a full disk on its last write.
    func testAFileCutShortFailsTheBuild() async throws {
        let build = context(), tiles = try compiled(build)
        try mkgmap.on(.card, "head -c 900 \"$D/map.img\" > \"$OUT/gmapsupp.img\"; exit 0")
        do {
            _ = try await write(build, tiles)
            XCTFail("took a file cut short")
        } catch {
            guard case BuildError.cutShort = error else { return XCTFail("\(error)") }
        }
        try mkgmap.on(.card, "exit 0")
        do {
            _ = try await write(build, tiles)
            XCTFail("took no file at all")
        } catch {
            guard case BuildError.noOutput = error else { return XCTFail("\(error)") }
        }
    }

    /// A file with a hole at its end is as long without taking the room.
    func testAFilePastTheLimitOfACardIsPackedAgainWithMoreRoom() async throws {
        let long = """
            cp "$D/map.img" "$OUT/gmapsupp.img"
            dd if=/dev/zero of="$OUT/gmapsupp.img" bs=1 count=0 seek=4294967296 2>/dev/null
            """
        try mkgmap.on(.card, "if once; then \(long); exit 0; fi")
        var build = context(), tiles = try compiled(build)
        _ = try await write(build, tiles)
        XCTAssertEqual(mkgmap.runs(.card).count, 2)
        XCTAssertTrue(build.log.snapshot().contains { $0.text.contains("packing again with more room") })

        try mkgmap.on(.card, "\(long); exit 0")
        build = context { $0.splitMode = .count(1) }
        tiles = try compiled(build)
        _ = try await write(build, tiles)
        XCTAssertEqual(mkgmap.runs(.card).count, 3, "a count of files is kept")
        XCTAssertTrue(build.log.snapshot().contains { $0.text.contains("will not copy onto a card") })
    }

    func testTheFilesOfAnAttemptPastTheLimitGoBeforeTheNext() async throws {
        let long = """
            cp "$D/map.img" "$OUT/gmapsupp.img"
            dd if=/dev/zero of="$OUT/gmapsupp.img" bs=1 count=0 seek=4294967296 2>/dev/null
            """
        try mkgmap.on(.card, "if once; then \(long); exit 0; fi")
        let build = context(),
            tiles = try compiled(build, 3).map { tile in
                let handle = try FileHandle(forWritingTo: tile.url)
                try handle.truncate(atOffset: 1_600_000_000)
                try handle.close()
                return CompiledTile(tile: tile.tile, url: tile.url, size: FileTools.size(of: tile.url))
            }
        let files = try await write(build, tiles)
        XCTAssertEqual(mkgmap.runs(.card).count, 2 + files.count, "a first attempt of 2 files, then these")
        let root = build.recipe.workDirectory.appendingPathComponent("build", isDirectory: true)
        let left = Set(FileTools.contents(of: root).map(\.lastPathComponent)).subtracting(["tiles"])
        XCTAssertEqual(left, Set(files.map { $0.deletingLastPathComponent().lastPathComponent }))
    }

    func testAFileOfExactlyTheLimitStillFitsACard() async throws {
        try mkgmap.on(
            .card,
            """
            cp "$D/map.img" "$OUT/gmapsupp.img"
            dd if=/dev/zero of="$OUT/gmapsupp.img" bs=1 count=0 seek=4294967295 2>/dev/null
            exit 0
            """
        )
        let build = context(), tiles = try compiled(build)
        _ = try await write(build, tiles)
        XCTAssertEqual(mkgmap.runs(.card).count, 1)
        XCTAssertFalse(build.log.snapshot().contains { $0.text.contains("FAT32") })
    }

    private func compiled(_ build: BuildContext, _ count: Int = 2) throws -> [CompiledTile] {
        let root = build.recipe.workDirectory.appendingPathComponent("build/tiles", isDirectory: true)
        Paths.ensure(root)
        return try (0..<count).map { index in
            let id = "\(build.recipe.mapIDBase + index)", url = root.appendingPathComponent("\(id).img")
            FileTools.removeIfPresent(url)
            try FileTools.copy(mkgmap.folder.appendingPathComponent("map.img"), to: url)
            let west = Int32(index) * MapUnits.grain
            return CompiledTile(
                tile: MapTile(
                    mapID: id,
                    area: TileArea(minLat: 0, minLon: west, maxLat: MapUnits.grain, maxLon: west + MapUnits.grain),
                    description: "",
                    input: url
                ),
                url: url,
                size: FileTools.size(of: url)
            )
        }
    }

    private func write(_ build: BuildContext, _ tiles: [CompiledTile]) async throws -> [URL] {
        try await CardFiles(
            context: build,
            launcher: mkgmap.launcher,
            pack: PackOptions(
                recipe: build.recipe,
                launcher: mkgmap.launcher,
                map: MapOptions(recipe: build.recipe, copyright: nil),
                warm: WarmStartPlan(),
                logging: MkgmapLogging.install(in: build.recipe.workDirectory),
                typ: nil
            ),
            buildRoot: build.recipe.workDirectory.appendingPathComponent("build", isDirectory: true)
        )
        .write(tiles, report: .silent)
    }
}
#endif

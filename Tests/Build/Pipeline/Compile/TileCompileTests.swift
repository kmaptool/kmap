import XCTest

@testable import kmap

final class TileCompileTests: XCTestCase {
    private let allButTheEnd = """
        for id in 63000001 63000002; do cp "$D/map.img" "$OUT/$id.img"; done
        """

    func testMkgmapCompilesATile() async throws {
        let toolchain = try RealMkgmap.install()
        let launcher = try MkgmapLauncher(toolchain)
        let input = try scratchFolder().appendingPathComponent("in.osm")
        try FileTools.write(
            """
            <?xml version='1.0' encoding='UTF-8'?>
            <osm version='0.6'>
            <node id='1' version='1' lat='44.95' lon='34.10'/>
            <node id='2' version='1' lat='44.96' lon='34.11'/>
            <way id='1' version='1'><nd ref='1'/><nd ref='2'/><tag k='highway' v='track'/></way>
            </osm>
            """,
            to: input
        )
        let build = PipelineFixture.context(workRoot: try scratchFolder())
        let tiles = TileSet(
            tiles: [
                MapTile(
                    mapID: "63000001",
                    area: TileArea(minLat: 0, minLon: 0, maxLat: 1, maxLon: 1),
                    description: "test",
                    input: input
                )
            ],
            nodeCap: 1_000_000
        )
        let (tileDir, argsFile) = try CompileStage(context: build, relief: Relief(build)).writeTileArgs(tiles)
        try await TileCompile(
            context: build,
            relief: Relief(build),
            launcher: launcher,
            tiles: tiles,
            outputDir: tileDir,
            warm: WarmStartPlan(cache: nil),
            logging: MkgmapLogging.install(in: build.recipe.workDirectory)
        )
        .run(["--output-dir=\(tileDir.path)", "-c", argsFile.path])
        XCTAssertTrue(FileTools.exists(tileDir.appendingPathComponent("63000001.img")))
    }

    #if !os(Windows)
    /// mkgmap may report it and exit with 0.
    func testAnOverflowFailsWithTheTilesItNames() async throws {
        for end in ["exit 0", "exit 1"] {
            do {
                _ = try await compile("echo 'SEVERE (63000002.osm.pbf): RGN section is too big'; \(end)")
                XCTFail("overflowed, and passed")
            } catch {
                guard case BuildError.tileTooDense(500_000, failed: [63_000_002]) = error else {
                    return XCTFail("\(error)")
                }
            }
        }
    }

    func testALackOfMemoryIsNamedWithTheHeap() async throws {
        do {
            _ = try await compile("echo 'java.lang.OutOfMemoryError: Java heap space'; exit 1")
            XCTFail("ran out of memory, and passed")
        } catch {
            guard case BuildError.javaOutOfMemory(3) = error else { return XCTFail("\(error)") }
        }
    }

    /// N00E000 is of the map.
    func testCellsBeyondTheMapWithNoElevationAreCounted() async throws {
        let cells = ["N45E006", "N45E007", "N00E000"].map { "echo 'HGTReader: \($0) not found'" }
        let build = try await compile(cells.joined(separator: "; "))
        let words = tn(
            "%d elevation cell(s) beyond the region's outline have no data —"
                + " the relief there reads as sea level, and so does the map",
            2
        )
        XCTAssertTrue(build.log.snapshot().contains { $0.text == words })
    }

    /// The fetch had no coastline data: N00E000 of the map may be sea, and mkgmap has that data.
    func testLandOfTheMapWithNoElevationIsNamed() async throws {
        for (said, told) in [("N00E000", 1), ("N45E006", 0)] {
            let build = try await compile("echo 'HGTReader: \(said) not found'", unsure: [DegreeCell(lat: 0, lon: 0)])
            let words = UnreachedCells.unpublished(["N00E000"])
            XCTAssertEqual(build.log.snapshot().filter { $0.severity == .warn && $0.text == words }.count, told, said)
        }
    }

    /// The JVM writes its recording on exit.
    func testOnlyTheRecordingMayFailOnceEveryTileIsWritten() async throws {
        let build = try await compile(
            allButTheEnd + "\necho 'Number of ExitExceptions: 0'; exit 1",
            java: 25,
            warm: recording
        )
        XCTAssertTrue(build.log.snapshot().contains { $0.text.contains("could not keep the warm start") })
        do {
            _ = try await compile(allButTheEnd + "\nexit 1", java: 25, warm: recording)
            XCTFail("mkgmap did not say it finished")
        } catch {
            guard case ProcessRunError.failed = error else { return XCTFail("\(error)") }
        }
        do {
            _ = try await compile(allButTheEnd + "\necho 'Number of ExitExceptions: 0'; exit 1")
            XCTFail("nothing was recorded")
        } catch {
            guard case ProcessRunError.failed = error else { return XCTFail("\(error)") }
        }
    }

    func testWhatWasRecordedIsKeptAsTheCache() async throws {
        let plan = Locked(WarmStartPlan())
        let build = try await compile("", java: 25) { mkgmap in
            let made = recording(mkgmap)
            plan.withLock { $0 = made }
            return made
        }
        let made = plan.withLock { $0 }
        XCTAssertEqual(try String(contentsOf: try XCTUnwrap(made.cache), encoding: .utf8), "cache\n")
        XCTAssertFalse(FileTools.exists(try XCTUnwrap(made.recording)))
        XCTAssertTrue(build.log.snapshot().contains { $0.text.hasPrefix("mkgmap starts warm from now on") })
    }

    private func compile(
        _ lines: String,
        java: Int = 21,
        unsure: Set<DegreeCell> = [],
        warm: (StandInMkgmap) -> WarmStartPlan = { _ in WarmStartPlan() }
    ) async throws -> BuildContext {
        let tools = try scratchFolder(), mkgmap = try StandInMkgmap(in: tools, java: java)
        try mkgmap.on(.compile, lines)
        let build = PipelineFixture.context(workRoot: try scratchFolder()) {
            let box = BBox(minLon: 0.2, minLat: 0.2, maxLon: 0.8, maxLat: 0.8)
            $0.region = Region(id: "test/here", name: "Here", parentID: nil, pbfURL: nil, bbox: box, boxes: [box])
            $0.familyID = 6300
            $0.heapGB = 3
        }
        Paths.ensure(build.recipe.workDirectory)
        let tiles = TileSet(
            tiles: ["63000001", "63000002"].map {
                MapTile(
                    mapID: $0,
                    area: TileArea(minLat: 0, minLon: 0, maxLat: 1, maxLon: 1),
                    description: "test",
                    input: URL(fileURLWithPath: "/in")
                )
            },
            nodeCap: 500_000
        )
        let relief = Relief(build)
        relief.unsure.withLock { $0 = unsure }
        let (folder, arguments) = try CompileStage(context: build, relief: relief).writeTileArgs(tiles)
        try await TileCompile(
            context: build,
            relief: relief,
            launcher: mkgmap.launcher,
            tiles: tiles,
            outputDir: folder,
            warm: warm(mkgmap),
            logging: MkgmapLogging.install(in: build.recipe.workDirectory)
        )
        .run(["--output-dir=\(folder.path)", "-c", arguments.path])
        return build
    }

    private func recording(_ mkgmap: StandInMkgmap) -> WarmStartPlan {
        WarmStartPlan(
            options: ["-XX:AOTMode=record", "-XX:AOTConfiguration=\(mkgmap.folder.path)/x.aotconf"],
            recording: mkgmap.folder.appendingPathComponent("x.aotconf"),
            cache: mkgmap.folder.appendingPathComponent("x.aot")
        )
    }
    #endif
}

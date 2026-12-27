import XCTest

@testable import kmap

final class SplitStageTests: SplitTestCase {
    func testTheTilesCarryWhatMkgmapReads() async throws {
        let build = try build(), input = try input()
        var annotated: [String]?
        let set = try await stage(build).run([input], cut: TileCut(nodes: 1_000_000), annotated: &annotated)
        XCTAssertEqual(annotated?.map { URL(fileURLWithPath: $0).lastPathComponent }, ["annotated.osm.pbf"])
        XCTAssertEqual(set.nodeCap, 1_000_000)
        let tile = try XCTUnwrap(set.tiles.first)
        XCTAssertEqual(tile.mapID, "\(build.recipe.mapIDBase)")
        XCTAssertTrue(FileTools.exists(tile.input))
        XCTAssertTrue(tile.bbox.contains(lat: degrees(scaled(1024)), lon: degrees(scaled(100))))
        XCTAssertEqual(
            tile.arguments,
            "mapname: \(tile.mapID)\ndescription: \(build.recipe.headerDescription)\ninput-file: \(tile.input.path)"
        )
        XCTAssertEqual(build.board.status(of: .split), .done)
    }

    func testARoundAfterAnOverflowCutsTheSameFilesFiner() async throws {
        let build = try build(), input = try input()
        var annotated: [String]? = [input.path]
        let areas = [area(0, 0, 4096 * 4, 2048 * 4), area(0, 2048 * 4, 4096 * 4, 4096 * 4)]
        let set = try await stage(build).run(
            [path("gone.osm.pbf")],
            cut: TileCut(nodes: 1_000_000, areas: areas),
            annotated: &annotated
        )
        XCTAssertEqual(set.tiles.map(\.area), areas)
        XCTAssertEqual(annotated, [input.path])
    }

    func testAStopEndsTheStage() async throws {
        let build = try build(), input = try input()
        build.control.cancel()
        var annotated: [String]? = [input.path]
        do {
            _ = try await stage(build).run([input], cut: TileCut(nodes: 1_000_000), annotated: &annotated)
            XCTFail("split after a stop")
        } catch {
            XCTAssertTrue(error is CancellationError, "\(error)")
        }
    }

    #if !os(Windows)
    func testAPatchedMkgmapIsGivenTheShapesPastTheFrame() async throws {
        func held(patched: Bool) async throws -> Int {
            let mkgmap = try StandInMkgmap(in: try scratchFolder(), patched: patched), plain = try build()
            let build = BuildContext(
                recipe: plain.recipe,
                settings: mkgmap.settings,
                toolchain: mkgmap.toolchain,
                log: plain.log
            )
            let url = path("wood.osm.pbf"), writer = try PBFWriter(to: url)
            writer.header()
            let west = scaled(2048) + 200, corners = [(400, west), (400, west + 300), (700, west + 300), (700, west)]
            writer.nodes(
                corners.enumerated().map {
                    PBFNode(id: Int64($0 + 1), lat: degrees(Int32($1.0)), lon: degrees($1.1), tags: [])
                }
            )
            writer.ways([PBFWay(id: 1, refs: [1, 2, 3, 4, 1], tags: [("natural", "wood")])])
            try writer.finish()
            var annotated: [String]? = [url.path]
            let set = try await stage(build).run(
                [url],
                cut: TileCut(nodes: 1_000_000, areas: sideBySide),
                annotated: &annotated
            )
            return try TagReader.read(set.tiles[0].input).ways.count
        }
        let plain = try await held(patched: false), patched = try await held(patched: true)
        XCTAssertEqual(plain, 0)
        XCTAssertEqual(patched, 1)
    }
    #endif

    private func build(_ change: (inout BuildRecipe) -> Void = { _ in }) throws -> BuildContext {
        PipelineFixture.context(workRoot: try scratchFolder()) {
            $0.codePage = CodePage.utf8
            $0.descriptions = .off
            $0.healRoadEnds = false
            $0.contours = false
            change(&$0)
        }
    }

    private func stage(_ build: BuildContext) -> SplitStage {
        SplitStage(
            context: build,
            annotate: AnnotateStep(context: build, contours: Task { [] }, terrain: Gate())
        )
    }

    private func input() throws -> URL {
        try extract("in.osm.pbf", nodes: [(1, 100), (2, 200)], ways: [(1, [1, 2])])
    }
}

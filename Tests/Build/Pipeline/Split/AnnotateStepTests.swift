import XCTest

@testable import kmap

final class AnnotateStepTests: SplitTestCase {
    func testEachRegionGivesItsFileInTheirOrder() async throws {
        let build = try build()
        let extracts = [
            try extract("a.osm.pbf", nodes: [(1, 100)]), try extract("b.osm.pbf", nodes: [(2, 200)])
        ]
        let files = try await annotate(extracts, build)
        XCTAssertEqual(
            files.map { URL(fileURLWithPath: $0).lastPathComponent },
            ["annotated-0.osm.pbf", "annotated-1.osm.pbf"]
        )
        XCTAssertEqual(lanes(build), 0)
    }

    func testAnExtractThatDoesNotReadIsBuiltWithoutThePass() async throws {
        let build = try build(contours: true)
        let broken = path("broken.osm.pbf"), whole = try extract("b.osm.pbf", nodes: [(2, 200)])
        let contour = try extract("contour0000.osm.pbf", nodes: [(3, 300)])
        try FileTools.write(Data("not a pbf".utf8), to: broken)
        let files = try await annotate([broken, whole], build, contours: Task { [contour] })
        XCTAssertEqual(files.prefix(2), [broken.path, contour.path])
        XCTAssertEqual(files.count, 3)
        XCTAssertTrue(build.log.snapshot().contains { $0.text.hasPrefix("annotation failed") })
    }

    func testElevationThatFailedFailsTheStep() async throws {
        let build = try build(contours: true)
        let extracts = [try extract("a.osm.pbf", nodes: [(1, 100)])]
        do {
            _ = try await annotate(extracts, build, contours: Task { throw BuildError.noElevationTiles })
            XCTFail("annotated with no contours")
        } catch {
            guard case BuildError.noElevationTiles = error else { return XCTFail("\(error)") }
        }
        XCTAssertEqual(lanes(build), 0)
    }

    /// Without a scan the contours are traced before the pass, not during it.
    func testTheContoursAreAddedWithoutAScanToo() async throws {
        let build = PipelineFixture.context(workRoot: try scratchFolder()) {
            $0.codePage = CodePage.utf8
            $0.descriptions = .off
            $0.healRoadEnds = false
            $0.routable = false
            $0.contours = true
        }
        XCTAssertFalse(AnnotateScope(recipe: build.recipe).scansFeatures)
        let contour = try extract("contour0000.osm.pbf", nodes: [(3, 300)])
        let files = try await annotate(
            [try extract("a.osm.pbf", nodes: [(1, 100)])],
            build,
            contours: Task { [contour] }
        )
        XCTAssertEqual(files.count, 1)
        XCTAssertEqual(Set(try TagReader.read(URL(fileURLWithPath: files[0])).nodes.keys), [1, 3])
    }

    /// The splitter takes an id once.
    func testWhatTheRepairOfEachRegionInventsHasIDsOfItsOwn() async throws {
        let build = PipelineFixture.context(workRoot: try scratchFolder(), regions: 2) {
            $0.codePage = CodePage.utf8
            $0.descriptions = .off
            $0.healRoadEnds = true
            $0.routable = true
            $0.contours = false
        }
        Paths.ensure(build.recipe.workDirectory)
        let terrain = Gate<[URL]>()
        terrain.open([])
        let files = try await AnnotateStep(context: build, contours: Task { [] }, terrain: terrain)
            .run([try roads("a.osm.pbf"), try roads("b.osm.pbf")], report: .silent)
        let made = try files.map { file -> Set<Int64> in
            let read = try TagReader.read(URL(fileURLWithPath: file))
            return Set(read.nodes.keys).union(read.ways.keys).filter { $0 >= 1 << 40 }
        }
        XCTAssertFalse(made[0].isEmpty)
        XCTAssertFalse(made[1].isEmpty)
        XCTAssertTrue(made[0].isDisjoint(with: made[1]))
    }

    func testLabelsLoseWhatTheCodePageLacks() async throws {
        let build = try build()
        let extract = try roads("a.osm.pbf") { $0[0].tags = [("name", "Caf\u{e9} \u{1F600}")] }
        let files = try await annotate([extract], build)
        let name = try TagReader.read(URL(fileURLWithPath: files[0])).nodes[1]?["name"]
        XCTAssertEqual(name, "Caf\u{e9}")
    }

    func testADescriptionThatRepeatsTheNameGoesWithDescriptions() async throws {
        let tags = [("natural", "spring"), ("name", "Lorem"), ("description", "Lorem")]
        let kept = try await annotatedName(tags) { $0.codePage = CodePage.westernEuropean }
        XCTAssertEqual(kept?["description"], "Lorem")
        let dropped = try await annotatedName(tags) {
            $0.codePage = CodePage.westernEuropean
            $0.descriptions = .street
        }
        XCTAssertNil(dropped?["description"])
    }

    /// The scans go on without it; the plan does not.
    func testTheRoadRepairWaitsForTheRelief() async throws {
        let build = PipelineFixture.context(workRoot: try scratchFolder()) {
            $0.codePage = CodePage.utf8
            $0.descriptions = .off
            $0.healRoadEnds = true
            $0.routable = true
            $0.contours = false
        }
        Paths.ensure(build.recipe.workDirectory)
        build.board.set(.split, .running, "")
        let terrain = Gate<[URL]>(), extract = try roads("a.osm.pbf"), ended = Gate<Bool>()
        let run = Task {
            let files = try await AnnotateStep(context: build, contours: Task { [] }, terrain: terrain)
                .run([extract], report: .silent)
            ended.open(true)
            return files
        }
        defer { terrain.open([]) }
        try await eventually("the wait for the relief", within: 10) {
            build.board.stages.first { $0.id == .split }?.isWaiting ?? false
        }
        XCTAssertNil(ended.opened)
        terrain.open([])
        _ = try await settled(run, "the pass").get()
    }

    /// mkgmap takes the first tag of its list, whether it reads or not.
    func testANameTheCodePageLacksGivesWayToTheNext() async throws {
        let georgian = "\u{10D6}\u{10DD}\u{10E4}"
        for tag in ["name", "name:ru"] {
            let tags = [(tag, georgian), (tag == "name" ? "name:en" : "name", "Zop")]
            let label = try await annotatedName(tags) { $0.codePage = CodePage.cyrillic }
            XCTAssertEqual(label?[tag] ?? label?["name"], "Zop", tag)
        }
    }

    private func build(contours: Bool = false) throws -> BuildContext {
        PipelineFixture.context(workRoot: try scratchFolder(), regions: 2) {
            $0.codePage = CodePage.westernEuropean
            $0.descriptions = .off
            $0.healRoadEnds = false
            $0.contours = contours
        }
    }

    private func annotate(
        _ extracts: [URL],
        _ build: BuildContext,
        contours: Task<[URL], Error> = Task { [] }
    ) async throws -> [String] {
        Paths.ensure(build.recipe.workDirectory)
        build.board.set(.split, .running, "")
        return try await AnnotateStep(context: build, contours: contours, terrain: Gate())
            .run(extracts, report: .silent)
    }

    private func lanes(_ build: BuildContext) -> Int? { build.board.stages.first { $0.id == .split }?.lanes }

    /// A track that ends 2 m short of another, with a kerb between.
    private func roads(_ name: String, _ change: (inout [PBFNode]) -> Void = { _ in }) throws -> URL {
        let url = path(name), writer = try PBFWriter(to: url), metre = 1.0 / 111_320
        writer.header()
        var nodes = [
            (44.5, 34.500), (44.5, 34.502), (44.5 + 2 * metre, 34.501), (44.502, 34.501),
            (44.5 + metre, 34.5005), (44.5 + metre, 34.5015)
        ]
        .enumerated().map {
            PBFNode(id: Int64($0 + 1), lat: $1.0, lon: $1.1, tags: [])
        }
        change(&nodes)
        writer.nodes(nodes)
        writer.ways([
            PBFWay(id: 1, refs: [1, 2], tags: [("highway", "track")]),
            PBFWay(id: 2, refs: [3, 4], tags: [("highway", "track")]),
            PBFWay(id: 3, refs: [5, 6], tags: [("barrier", "kerb")])
        ])
        try writer.finish()
        return url
    }

    private func annotatedName(
        _ tags: [(String, String)],
        _ change: (inout BuildRecipe) -> Void
    ) async throws
        -> [String: String]?
    {
        let build = PipelineFixture.context(workRoot: try scratchFolder()) {
            $0.descriptions = .off
            $0.healRoadEnds = false
            $0.contours = false
            change(&$0)
        }
        let files = try await annotate([try roads("a.osm.pbf") { $0[0].tags = tags }], build)
        return try TagReader.read(URL(fileURLWithPath: files[0])).nodes[1]
    }
}

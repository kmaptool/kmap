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

    /// In a map with nothing else to do the scans do not wait for the contours either.
    func testTheScansGoOnWhileTheContoursAreTraced() async throws {
        let build = PipelineFixture.context(workRoot: try scratchFolder()) {
            $0.codePage = CodePage.utf8
            $0.descriptions = .off
            $0.healRoadEnds = false
            $0.contours = true
        }
        Paths.ensure(build.recipe.workDirectory)
        build.board.set(.split, .running, "")
        let region = try extract("a.osm.pbf", nodes: [(1, 100)])
        let contour = try extract("contour0000.osm.pbf", nodes: [(3, 300)])
        let traced = Gate<[URL]>(), done = Locked(0.0)
        let run = Task {
            try await AnnotateStep(
                context: build,
                contours: Task { await traced.value },
                terrain: Gate()
            )
            .run([region], report: ProgressReport { fraction in done.withLock { $0 = fraction } })
        }
        defer { traced.open([contour]) }
        try await eventually("the scans", within: 10) { done.withLock { $0 } > 0.3 }
        traced.open([contour])
        let files = try await settled(run, "the pass").get()
        XCTAssertEqual(Set(try TagReader.read(URL(fileURLWithPath: files[0])).nodes.keys), [1, 3])
    }

    /// Whatever else is requested, and in each region.
    func testRepeatedVenuesAreMarkedInEveryMap() async throws {
        let build = PipelineFixture.context(workRoot: try scratchFolder(), regions: 2) {
            $0.codePage = CodePage.utf8
            $0.descriptions = .off
            $0.healRoadEnds = false
            $0.contours = false
        }
        let files = try await annotate([try school("a.osm.pbf"), try school("b.osm.pbf")], build)
        XCTAssertEqual(files.count, 2)
        for file in files {
            let ways = try TagReader.read(URL(fileURLWithPath: file)).ways
            XCTAssertEqual(ways.filter { $0.value[KmapTag.repeatedVenue] != nil }.map(\.key), [2], file)
        }
    }

    /// The page has them, and the letters join by them.
    func testTheJoinersOfAPersianNameStayOnAnArabicMap() async throws {
        let name = "\u{0645}\u{06CC}\u{200C}\u{0631}\u{0648}\u{0645}"
        let url = path("a.osm.pbf"), writer = try PBFWriter(to: url)
        writer.header()
        writer.nodes([PBFNode(id: 1, lat: 35, lon: 51, tags: [("name", name)])])
        try writer.finish()
        for (codePage, stays) in [(CodePage.arabic, true), (CodePage.cyrillic, false)] {
            let build = PipelineFixture.context(workRoot: try scratchFolder()) {
                $0.codePage = codePage
                $0.contours = false
                $0.healRoadEnds = false
            }
            let files = try await annotate([url], build)
            let read = try TagReader.read(URL(fileURLWithPath: files[0])).nodes[1]?["name"]
            XCTAssertEqual(read == name, stays, "\(codePage)")
        }
    }

    /// Only the second extract has the node of the school.
    func testAVenueGoesByThePlacesOfAllRegions() async throws {
        let extracts = try [false, true].map { hasNode in
            let url = path("\(hasNode).osm.pbf"), writer = try PBFWriter(to: url)
            writer.header()
            let corners = [(0.0, 0.0), (0, 0.01), (0.01, 0.01), (0.01, 0)]
            writer.nodes(
                corners.enumerated().map { PBFNode(id: Int64($0 + 1), lat: 44.5 + $1.0, lon: 34.5 + $1.1, tags: []) }
                    + (hasNode ? [PBFNode(id: 5, lat: 44.505, lon: 34.505, tags: [("amenity", "school")])] : [])
            )
            let tags = [("amenity", "school"), ("addr:housenumber", "5")]
            writer.ways([PBFWay(id: 1, refs: [1, 2, 3, 4, 1], tags: tags)])
            try writer.finish()
            return url
        }
        for order in [extracts, extracts.reversed()] {
            let build = PipelineFixture.context(workRoot: try scratchFolder(), regions: 2) {
                $0.contours = false
                $0.healRoadEnds = false
            }
            for file in try await annotate(order, build) {
                let read = try TagReader.read(URL(fileURLWithPath: file))
                XCTAssertNotNil(read.ways[1]?[KmapTag.repeatedVenue], file)
                if let node = read.nodes[5] { XCTAssertEqual(node["addr:housenumber"], "5") }
            }
        }
    }

    /// The splitter takes an id once.
    func testWhatTheRepairOfEachRegionInventsHasIDsOfItsOwn() async throws {
        let build = repairing(regions: 2)
        let terrain = Gate<[URL]>()
        terrain.open([])
        let files = try await AnnotateStep(context: build, contours: Task { [] }, terrain: terrain)
            .run([try roads("a.osm.pbf"), try roads("b.osm.pbf", after: 10)], report: .silent)
        let made = try files.map { file -> Set<Int64> in
            let read = try TagReader.read(URL(fileURLWithPath: file))
            return Set(read.nodes.keys).union(read.ways.keys).filter { $0 >= 1 << 40 }
        }
        XCTAssertFalse(made[0].isEmpty)
        XCTAssertFalse(made[1].isEmpty)
        XCTAssertTrue(made[0].isDisjoint(with: made[1]))
    }

    /// The first region has no road ends in its ground, and the second has them all.
    func testAnEndIsRepairedByTheRegionItsGroundIsOf() async throws {
        let written = try await repaired([try roads("a.osm.pbf"), try roads("b.osm.pbf")], from: [10, 34])
        let links = written.map { $0.ways.map(\.id).filter(InventedIDs.all.contains) }
        XCTAssertEqual(links[0], [])
        XCTAssertEqual(links[1].count, 1)
        XCTAssertTrue(InventedIDs.slice(ofRegion: 1).contains(links[1][0]))
    }

    /// Only the second extract has the road of the gate.
    func testABarrierHasTheKindOfAllTheRegions() async throws {
        let extracts = try [false, true].map { hasRoad in
            let url = path("\(hasRoad).osm.pbf"), writer = try PBFWriter(to: url)
            writer.header()
            writer.nodes([
                PBFNode(id: 1, lat: 44.5, lon: 34.5, tags: [("barrier", "gate")]),
                PBFNode(id: 2, lat: 44.5, lon: 34.502, tags: [])
            ])
            if hasRoad { writer.ways([PBFWay(id: 1, refs: [1, 2], tags: [("highway", "track")])]) }
            try writer.finish()
            return url
        }
        let files = try await annotate(extracts, try build())
        for file in files {
            XCTAssertEqual(try TagReader.read(URL(fileURLWithPath: file)).nodes[1]?["kmap:on"], "path", file)
        }
    }

    /// The ends of the 2 tracks are 2 m apart, and the second region repairs them.
    func testARepairIsInTheFilesOfAllTheRegions() async throws {
        let written = try await repaired([try ends("a.osm.pbf"), try ends("b.osm.pbf")], from: [10, 34])
        XCTAssertEqual(written.map { $0.ways.map(\.refs) }, [[[1, 2], [2, 4]], [[1, 2], [2, 4]]])
    }

    /// The smaller extract goes first, and only in it is the dead end mapped as one. Both regions
    /// have its ground.
    func testAnEndIsJudgedOnceForAllTheRegions() async throws {
        let small = try roads("a.osm.pbf") { $0[2].tags = [("noexit", "yes")] }
        let large = try roads("b.osm.pbf") { nodes in
            nodes += (100..<400).map { PBFNode(id: $0, lat: 44.6, lon: 34.6, tags: [("name", "\($0 * $0)")]) }
        }
        XCTAssertLessThan(FileTools.size(of: small), FileTools.size(of: large))
        for extracts in [[small, large], [large, small]] {
            let written = try await repaired(extracts, from: [34, 34])
            XCTAssertEqual(written.map { $0.ways.map(\.id) }, [[1, 2, 3], [1, 2, 3]])
        }
    }

    /// The first extract has no road near the end, or cannot be read.
    func testAnEndThatARegionDoesNotJudgeIsLeftToTheNext() async throws {
        let large = try roads("b.osm.pbf") { nodes in
            nodes += (100..<400).map { PBFNode(id: $0, lat: 44.6, lon: 34.6, tags: [("name", "\($0 * $0)")]) }
        }
        let alone = path("a.osm.pbf")
        let writer = try PBFWriter(to: alone)
        writer.header()
        writer.nodes([
            PBFNode(id: 3, lat: 44.5 + 2.0 / 111_320, lon: 34.501, tags: []),
            PBFNode(id: 4, lat: 44.502, lon: 34.501, tags: [])
        ])
        writer.ways([PBFWay(id: 2, refs: [3, 4], tags: [("highway", "track")])])
        try writer.finish()
        let both = try await repaired([alone, large], from: [34, 34])
        XCTAssertEqual(both[1].ways.filter { InventedIDs.all.contains($0.id) }.count, 1)
        let broken = path("broken.osm.pbf")
        try FileTools.write(Data("not a pbf".utf8), to: broken)
        let build = repairing(regions: 2)
        let files = try await withOutlines(of: build, from: [34, 34]) {
            let terrain = Gate<[URL]>()
            terrain.open([])
            return try await AnnotateStep(context: build, contours: Task { [] }, terrain: terrain)
                .run([broken, large], report: .silent)
        }
        let ways = try TagReader.read(URL(fileURLWithPath: files[1])).ways
        XCTAssertEqual(ways.keys.filter(InventedIDs.all.contains).count, 1)
    }

    /// The earlier extract is of an older day, before the second track was mapped.
    func testAnEndThatAnOlderExtractDoesNotHaveIsRepaired() async throws {
        let large = try roads("b.osm.pbf") { nodes in
            nodes += (100..<400).map { PBFNode(id: $0, lat: 44.6, lon: 34.6, tags: [("name", "\($0 * $0)")]) }
        }
        let old = path("a.osm.pbf"), writer = try PBFWriter(to: old)
        writer.header()
        writer.nodes([
            PBFNode(id: 1, lat: 44.5, lon: 34.5, tags: []), PBFNode(id: 2, lat: 44.5, lon: 34.502, tags: [])
        ])
        writer.ways([PBFWay(id: 1, refs: [1, 2], tags: [("highway", "track")])])
        try writer.finish()
        let both = try await repaired([old, large], from: [34, 34])
        XCTAssertEqual(both[1].ways.filter { InventedIDs.all.contains($0.id) }.count, 1)
    }

    /// Without outlines both regions repair the same end.
    func testARegionHasTheRepairsOfTheOneBefore() async throws {
        let written = try await repaired([try roads("a.osm.pbf"), try roads("b.osm.pbf")], from: [])
        let links = written.map { $0.ways.map(\.id).filter(InventedIDs.all.contains) }
        XCTAssertEqual(links.map(\.count).sorted(), [0, 1])
    }

    /// Whichever of them it is.
    func testAFailedRegionDoesNotHoldTheNext() async throws {
        let broken = path("broken.osm.pbf")
        try FileTools.write(Data("not a pbf".utf8), to: broken)
        for at in 0..<4 {
            var extracts = try (0..<4).map { try roads("\($0).osm.pbf", after: Int64($0 * 10)) }
            extracts[at] = broken
            let build = repairing(regions: 4), terrain = Gate<[URL]>()
            terrain.open([])
            let run = Task { [extracts] in
                try await AnnotateStep(context: build, contours: Task { [] }, terrain: terrain)
                    .run(extracts, report: .silent)
            }
            let files = try await settled(run, "the regions beside \(at)").get()
            XCTAssertEqual(files.count, 4)
            XCTAssertEqual(files[at], broken.path)
        }
    }

    func testAStopEndsTheRegionsThatWaitForEachOther() async throws {
        let extracts = try (0..<4).map { try roads("\($0).osm.pbf", after: Int64($0 * 10)) }
        let build = repairing(regions: 4), terrain = Gate<[URL]>()
        defer { terrain.open([]) }
        build.board.set(.split, .running, "")
        let run = Task {
            try await AnnotateStep(context: build, contours: Task { [] }, terrain: terrain)
                .run(extracts, report: .silent)
        }
        try await eventually("the wait for the relief") {
            build.board.stages.first { $0.id == .split }?.isWaiting ?? false
        }
        build.control.cancel()
        run.cancel()
        terrain.open([])
        let ended = try await settled(run, "the stopped step")
        XCTAssertThrowsError(try ended.get())
        XCTAssertEqual(lanes(build), 0)
    }

    /// The splitter takes an id once.
    func testTheContoursAreInOneFile() async throws {
        let extracts = [try extract("a.osm.pbf", nodes: [(1, 100)]), try extract("b.osm.pbf", nodes: [(2, 200)])]
        let contour = try extract("contour0000.osm.pbf", nodes: [(3, 300)])
        let files = try await annotate(extracts, try build(contours: true), contours: Task { [contour] })
        let nodes = try files.map { Set(try TagReader.read(URL(fileURLWithPath: $0)).nodes.keys) }
        XCTAssertEqual(nodes, [[1, 3], [2]])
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

    func testADescriptionTheCodePageLacksGivesWayToTheNext() async throws {
        let georgian = "\u{10D6}\u{10DD}\u{10E4}"
        let tags = [("natural", "spring"), ("description", georgian), ("description:en", "Cold water")]
        let label = try await annotatedName(tags) {
            $0.codePage = CodePage.cyrillic
            $0.descriptions = .street
        }
        XCTAssertEqual(label?["description"], "Cold water")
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

    /// Its ground and its building, both tagged.
    private func school(_ name: String) throws -> URL {
        let url = path(name), writer = try PBFWriter(to: url)
        writer.header()
        let corners = [
            (0.0, 0.0), (0, 0.01), (0.01, 0.01), (0.01, 0), (0.002, 0.002), (0.002, 0.004), (0.004, 0.004),
            (0.004, 0.002)
        ]
        writer.nodes(
            corners.enumerated().map { PBFNode(id: Int64($0 + 1), lat: 44.5 + $1.0, lon: 34.5 + $1.1, tags: []) }
        )
        writer.ways([
            PBFWay(id: 1, refs: [1, 2, 3, 4, 1], tags: [("amenity", "school")]),
            PBFWay(id: 2, refs: [5, 6, 7, 8, 5], tags: [("amenity", "school")])
        ])
        try writer.finish()
        return url
    }

    /// A track that ends 2 m short of another, with a kerb between.
    /// - Parameter last: the ids go on from it, a degree east for each.
    private func roads(
        _ name: String,
        after last: Int64 = 0,
        _ change: (inout [PBFNode]) -> Void = { _ in }
    ) throws -> URL {
        let url = path(name), writer = try PBFWriter(to: url), metre = 1.0 / 111_320
        writer.header()
        var nodes = [
            (44.5, 34.500), (44.5, 34.502), (44.5 + 2 * metre, 34.501), (44.502, 34.501),
            (44.5 + metre, 34.5005), (44.5 + metre, 34.5015)
        ]
        .enumerated().map {
            PBFNode(id: last + Int64($0 + 1), lat: $1.0, lon: $1.1 + Double(last), tags: [])
        }
        change(&nodes)
        writer.nodes(nodes)
        writer.ways([
            PBFWay(id: last + 1, refs: [last + 1, last + 2], tags: [("highway", "track")]),
            PBFWay(id: last + 2, refs: [last + 3, last + 4], tags: [("highway", "track")]),
            PBFWay(id: last + 3, refs: [last + 5, last + 6], tags: [("barrier", "kerb")])
        ])
        try writer.finish()
        return url
    }

    /// 2 tracks with ends 2 m apart.
    private func ends(_ name: String) throws -> URL {
        let url = path(name), writer = try PBFWriter(to: url)
        writer.header()
        writer.nodes(
            [34.5, 34.501, 34.501025, 34.502].enumerated().map {
                PBFNode(id: Int64($0 + 1), lat: 44.5, lon: $1, tags: [])
            }
        )
        writer.ways([
            PBFWay(id: 1, refs: [1, 2], tags: [("highway", "track")]),
            PBFWay(id: 2, refs: [3, 4], tags: [("highway", "track")])
        ])
        try writer.finish()
        return url
    }

    private func repairing(regions: Int) -> BuildContext {
        let build = PipelineFixture.context(workRoot: path("work"), regions: regions) {
            $0.codePage = CodePage.utf8
            $0.descriptions = .off
            $0.healRoadEnds = true
            $0.routable = true
            $0.contours = false
        }
        Paths.ensure(build.recipe.workDirectory)
        return build
    }

    /// - Parameter wests: the regions are squares of 1 degree, east of these longitudes.
    private func repaired(_ extracts: [URL], from wests: [Double]) async throws -> [CollectedElements] {
        let build = repairing(regions: extracts.count)
        return try await withOutlines(of: build, from: wests) {
            let terrain = Gate<[URL]>()
            terrain.open([])
            return try await AnnotateStep(context: build, contours: Task { [] }, terrain: terrain)
                .run(extracts, report: .silent)
        }
        .map { file in
            var elements = CollectedElements()
            try PBFReader(url: URL(fileURLWithPath: file)).read(into: &elements)
            return elements
        }
    }

    private func withOutlines<Made>(
        of build: BuildContext,
        from wests: [Double],
        _ work: () async throws -> Made
    ) async throws -> Made {
        Paths.ensure(Paths.polyCache)
        let files = build.recipe.regions.map {
            Paths.polyCache.appendingPathComponent(FileTools.slugify($0.id) + ".poly")
        }
        defer { files.forEach { FileTools.removeIfPresent($0) } }
        for (file, west) in zip(files, wests) {
            let ring = [(west, 44.0), (west + 1, 44), (west + 1, 45), (west, 45)]
            try FileTools.write(PolyFile.text(name: "x", rings: [ring]), to: file)
        }
        return try await work()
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

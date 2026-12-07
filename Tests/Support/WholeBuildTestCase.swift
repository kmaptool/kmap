#if !os(Windows)
import XCTest

@testable import kmap

/// Builds of a small map from its own mirror, through a stand-in for mkgmap.
class WholeBuildTestCase: ReliefTestCase {
    private(set) var mkgmap: StandInMkgmap!
    private(set) var server: ExtractServer!
    private(set) var folder: URL!
    private let region = "test/whole-\(UUID().uuidString.prefix(8))"

    var cachedExtract: URL { Paths.cachedExtract(forRegion: region) }

    override func setUpWithError() throws {
        try super.setUpWithError()
        folder = try scratchFolder()
        let tools = folder.appendingPathComponent("tools", isDirectory: true)
        Paths.ensure(tools)
        mkgmap = try StandInMkgmap(in: tools)
        server = try ExtractServer(try extractBytes())
        let style = folder.appendingPathComponent("style", isDirectory: true)
        Paths.ensure(style)
        try FileTools.write("highway=track [0x0a resolution 22]\n", to: style.appendingPathComponent("lines"))
        addTeardownBlock { [cachedExtract] in
            FileTools.removeIfPresent(cachedExtract)
            CacheStamp.remove(besides: cachedExtract)
        }
    }

    override func tearDown() async throws {
        server?.stop()
        try await super.tearDown()
    }

    func recipe(_ change: (inout BuildRecipe) -> Void = { _ in }) -> BuildRecipe {
        let box = BBox(minLon: 34.2, minLat: 44.2, maxLon: 34.8, maxLat: 44.8)
        let style = folder.appendingPathComponent("style", isDirectory: true)
        return PipelineFixture.recipe(workRoot: folder.appendingPathComponent("work", isDirectory: true)) {
            $0.region = Region(
                id: region,
                name: "Whole",
                parentID: nil,
                pbfURL: server.url,
                bbox: box,
                boxes: [box]
            )
            $0.style = MapStyle(
                id: "own",
                name: "Own",
                summary: "",
                origin: .customDirectory(style),
                styleDirectory: style,
                typURL: nil,
                familyID: 6300,
                productID: 1
            )
            $0.outputDirectory = folder.appendingPathComponent("out", isDirectory: true)
            $0.codePage = CodePage.utf8
            $0.descriptions = .off
            $0.healRoadEnds = false
            $0.contours = false
            $0.demLayer = false
            $0.generateSea = false
            $0.searchIndex = false
            change(&$0)
        }
    }

    func context(_ change: (inout BuildRecipe) -> Void = { _ in }) -> BuildContext {
        let context = BuildContext(
            recipe: recipe(change),
            settings: mkgmap.settings,
            toolchain: mkgmap.toolchain,
            log: Log()
        )
        Paths.ensure(context.recipe.workDirectory)
        return context
    }

    func pipeline(_ change: (inout BuildRecipe) -> Void = { _ in }) -> BuildPipeline {
        BuildPipeline(recipe: recipe(change), settings: mkgmap.settings, toolchain: mkgmap.toolchain)
    }

    func extractBytes() throws -> Data {
        let url = folder.appendingPathComponent("source.osm.pbf"), writer = try PBFWriter(to: url)
        writer.header(bbox: (minLat: 44.2, minLon: 34.2, maxLat: 44.8, maxLon: 34.8))
        let nodes = (0..<400).map { index -> PBFWriter.Node in
            let lat = 44.25 + Double(index / 20) * 0.025, lon = 34.25 + Double(index % 20) * 0.025
            return PBFWriter.Node(id: Int64(index + 1), lat: lat, lon: lon, tags: [])
        }
        writer.nodes(nodes)
        writer.ways([PBFWriter.Way(id: 1, refs: [1, 2, 22], tags: [("highway", "track")])])
        try writer.finish()
        return try Data(contentsOf: url)
    }
}
#endif

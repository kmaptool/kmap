import XCTest

@testable import kmap

/// A map of 4 degree cells, N44E034 to N45E035, with its own elevation cache.
class ReliefTestCase: XCTestCase {
    /// The caches of a root given by hand are somebody's.
    private static let ownsTheRoot = ProcessInfo.processInfo.environment["KMAP_ROOT"] == nil

    override func setUpWithError() throws { try XCTSkipUnless(Self.ownsTheRoot, "KMAP_ROOT names a real cache") }

    override func tearDown() async throws {
        guard Self.ownsTheRoot else { return }
        try? FileManager.default.removeItem(at: Paths.hgtCache)
        try? FileManager.default.removeItem(at: Paths.polyCache)
    }

    func context(_ sources: String = "copernicus1", workRoot: URL? = nil, log: Log = Log()) -> BuildContext {
        let box = BBox(minLon: 34.2, minLat: 44.2, maxLon: 35.6, maxLat: 45.6)
        var recipe = PipelineFixture.recipe(workRoot: workRoot)
        recipe.region = Region(id: "test/here", name: "Here", parentID: nil, pbfURL: nil, bbox: box, boxes: [box])
        recipe.demSources = sources
        return PipelineFixture.context(recipe, log: log)
    }

    func relief(_ sources: String = "copernicus1") -> Relief { Relief(context(sources).recipe) }

    /// Cells that hold the name of their source.
    func plant(_ source: String, _ cells: [String]) throws {
        let folder = Paths.hgtCache.appendingPathComponent(source, isDirectory: true)
        Paths.ensure(folder)
        for cell in cells { try FileTools.write(Data(source.utf8), to: folder.appendingPathComponent(cell + ".hgt")) }
    }

    func outline(_ points: [(lon: Double, lat: Double)]) throws {
        Paths.ensure(Paths.polyCache)
        try FileTools.write(
            RegionOutline.polyText(name: "here", sections: [points]),
            to: Paths.polyCache.appendingPathComponent("test-here.poly")
        )
    }

    /// A cell of `side` samples a side, northmost row first.
    func plant(_ source: String, _ cell: String, side: Int, _ height: (_ row: Int, _ column: Int) -> Int16) throws {
        let folder = Paths.hgtCache.appendingPathComponent(source, isDirectory: true)
        Paths.ensure(folder)
        var bytes = Data(capacity: side * side * 2)
        for row in 0..<side {
            for column in 0..<side {
                withUnsafeBytes(of: height(row, column).bigEndian) { bytes.append(contentsOf: $0) }
            }
        }
        try FileTools.write(bytes, to: folder.appendingPathComponent(cell + ".hgt"))
    }
}

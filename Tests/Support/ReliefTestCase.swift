import XCTest

@testable import kmap

/// A map of 4 degree cells, N44E034 to N45E035, with an elevation cache of its own.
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

    func relief(_ sources: String = "copernicus1") -> Relief { Relief(context(sources)) }

    /// Whole tiles that begin with the name of their source.
    func plant(_ source: String, _ cells: [String]) throws {
        let folder = Paths.hgtCache.appendingPathComponent(source, isDirectory: true)
        Paths.ensure(folder)
        for cell in cells {
            let tile = folder.appendingPathComponent(cell + ".hgt")
            try FileTools.write(Data(source.utf8), to: tile)
            guard let grid = grid(of: source) else { continue }
            let file = try FileHandle(forWritingTo: tile)
            try file.truncate(atOffset: UInt64(grid.bytes))
            try file.close()
        }
    }

    func outline(_ points: [(lon: Double, lat: Double)]) throws {
        Paths.ensure(Paths.polyCache)
        try FileTools.write(
            PolyFile.text(name: "here", rings: [points]),
            to: Paths.polyCache.appendingPathComponent("test-here.poly")
        )
    }

    /// A whole tile, northmost row first. Its heights are given for `side` samples a side.
    func plant(_ source: String, _ cell: String, side: Int, _ height: (_ row: Int, _ column: Int) -> Int16) throws {
        let folder = Paths.hgtCache.appendingPathComponent(source, isDirectory: true)
        Paths.ensure(folder)
        let whole = grid(of: source)?.side ?? side
        let nearest = (0..<whole).map { $0 * (side - 1) / (whole - 1) }
        let rows = (0..<side).map { row in
            let heights = (0..<side).map { height(row, $0) }
            return Data(
                nearest.flatMap {
                    [UInt8(truncatingIfNeeded: heights[$0] >> 8), UInt8(truncatingIfNeeded: heights[$0])]
                }
            )
        }
        var bytes = Data(capacity: whole * whole * 2)
        for row in nearest { bytes.append(rows[row]) }
        try FileTools.write(bytes, to: folder.appendingPathComponent(cell + ".hgt"))
    }

    private func grid(of folder: String) -> HGTGrid? {
        DEMSources.all.first { $0.directoryName == folder }?.grid
    }
}

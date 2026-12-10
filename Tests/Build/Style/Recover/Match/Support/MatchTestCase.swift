import XCTest

@testable import kmap

class MatchTestCase: XCTestCase {
    var folder: URL!

    override func setUpWithError() throws {
        folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("matcher-\(UUID().uuidString.prefix(6))")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: self.folder) }
    }

    /// Node `n` on a grid 0.001 deg (about 47 map units) apart, never in another node's cell.
    func spot(_ n: Int64) -> (lat: Double, lon: Double) {
        (44.5 + Double(n / 100) * 0.001, 34.0 + Double(n % 100) * 0.001)
    }

    func cell(_ n: Int64) -> UInt64 {
        let at = spot(n)
        return GarminGrid.cell(lat: at.lat, lon: at.lon)
    }

    func ground(
        nodes: [Int64],
        ways: [(id: Int64, refs: [Int64], tags: [(String, String)])],
        relations: [PBFWriter.Relation] = []
    ) throws -> GroundIndex {
        let url = folder.appendingPathComponent("ground.osm.pbf")
        let writer = try PBFWriter(to: url)
        writer.header()
        writer.nodes(
            nodes.map {
                PBFWriter.Node(id: $0, lat: spot($0).lat, lon: spot($0).lon, tags: [])
            }
        )
        writer.ways(ways.map { PBFWriter.Way(id: $0.id, refs: $0.refs, tags: $0.tags) })
        writer.relations(relations)
        try writer.finish()
        return try GroundIndex(
            extract: url,
            frame: BBox(minLon: 33, minLat: 44, maxLon: 35, maxLat: 45)
        )
    }

    func named(_ cells: [Int64], in index: GroundIndex, ring: Bool = false) -> Int64? {
        ElementMatcher.way(of: cells.map(cell), in: index, ring: ring)
            .map { index.ways[Int($0)].id }
    }
}

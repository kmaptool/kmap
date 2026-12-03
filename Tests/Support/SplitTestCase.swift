import XCTest

@testable import kmap

/// Extracts either side of a tile border.
class SplitTestCase: XCTestCase {
    struct Tile {
        var nodes: Set<Int64> = []
        var lons: [Int64: Double] = [:]
        var ways: [Int64: [Int64]] = [:]
        var relations: Set<Int64> = []
        /// Every object written, repeats and all.
        var written = 0
    }

    struct TileReader: OSMSink {
        var tile = Tile()
        mutating func node(
            id: Int64,
            lat: Double,
            lon: Double,
            tags: ArraySlice<Int32>,
            block: OSMBlock
        ) {
            tile.written += 1
            tile.nodes.insert(id)
            tile.lons[id] = lon
        }
        mutating func way(
            id: Int64,
            refs: ArraySlice<Int64>,
            keys: ArraySlice<Int32>,
            values: ArraySlice<Int32>,
            block: OSMBlock
        ) {
            tile.written += 1
            tile.ways[id] = Array(refs)
        }
        mutating func relation(
            id: Int64,
            memberKinds: ArraySlice<Int32>,
            memberIDs: ArraySlice<Int64>,
            memberRoles: ArraySlice<Int32>,
            keys: ArraySlice<Int32>,
            values: ArraySlice<Int32>,
            block: OSMBlock
        ) {
            tile.written += 1
            tile.relations.insert(id)
        }
    }

    /// Spreads the fixtures wider than the shape overlap.
    static let fixtureScale: Int32 = 4

    private(set) var directory = URL(fileURLWithPath: "/tmp")

    var sideBySide: [TileArea] {
        [
            TileArea(
                minLat: 0,
                minLon: 0,
                maxLat: scaled(4096),
                maxLon: scaled(2048)
            ),
            TileArea(
                minLat: 0,
                minLon: scaled(2048),
                maxLat: scaled(4096),
                maxLon: scaled(4096)
            )
        ]
    }

    override func setUpWithError() throws {
        directory = try scratchFolder()
    }

    func path(_ name: String) -> URL { directory.appendingPathComponent(name) }

    func scaled(_ units: Int32) -> Int32 { units * Self.fixtureScale }

    func degrees(_ units: Int32) -> Double { MapUnits.degrees(units) }

    func splitTiles(inputs: [URL], areas: [TileArea]) throws -> [Tile] {
        let out = directory.appendingPathComponent("tiles-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        let splitter = TileSplitter(
            options: .init(
                inputs: inputs,
                outputDirectory: out,
                mapID: 63410001,
                maxNodes: 1_000_000,
                description: "test",
                areas: areas
            )
        ) { _ in }
        let result = try splitter.run()
        return try result.tiles.map { tile in
            var reader = TileReader()
            try PBFReader(url: out.appendingPathComponent("\(tile.mapID).osm.pbf"))
                .read(into: &reader)
            return reader.tile
        }
    }

    /// Longitudes are in map units before scaling.
    func extract(
        _ name: String,
        nodes: [(id: Int64, lon: Int32)],
        ways: [(id: Int64, refs: [Int64])] = [],
        relations: [PBFWriter.Relation] = []
    ) throws -> URL {
        let url = path(name)
        let writer = try PBFWriter(to: url)
        writer.header(
            bbox: (
                minLat: degrees(0), minLon: degrees(0),
                maxLat: degrees(scaled(4096)), maxLon: degrees(scaled(4096))
            )
        )
        writer.nodes(
            nodes.map {
                PBFWriter.Node(
                    id: $0.id,
                    lat: degrees(scaled(1024)),
                    lon: degrees(scaled($0.lon)),
                    tags: []
                )
            }
        )
        if !ways.isEmpty {
            writer.ways(
                ways.map {
                    PBFWriter.Way(
                        id: $0.id,
                        refs: $0.refs,
                        tags: [("highway", "track")]
                    )
                }
            )
        }
        if !relations.isEmpty { writer.relations(relations) }
        try writer.finish()
        return url
    }

    func area(_ minLat: Int32, _ minLon: Int32, _ maxLat: Int32, _ maxLon: Int32) -> TileArea {
        TileArea(minLat: minLat, minLon: minLon, maxLat: maxLat, maxLon: maxLon)
    }

    func nodeFile(_ name: String, _ blocks: [[(id: Int64, lat: Double, lon: Double)]]) throws -> URL {
        let url = path(name)
        let writer = try PBFWriter(to: url)
        writer.header()
        for block in blocks {
            writer.nodes(block.map { PBFWriter.Node(id: $0.id, lat: $0.lat, lon: $0.lon, tags: []) })
        }
        try writer.finish()
        return url
    }

    func placed(_ inputs: [URL], in areas: [TileArea]) throws -> NodeAreas {
        try NodePlacer(
            inputs: SplitInputs(inputs),
            lookup: AreaLookup(areas: areas),
            log: { _ in }
        ).place(counted: nil)
    }
}

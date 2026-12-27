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
        relations: [PBFRelation] = [],
        places: [Int64: (String, String)] = [:]
    ) throws -> GroundIndex {
        let url = folder.appendingPathComponent("ground.osm.pbf")
        let writer = try PBFWriter(to: url)
        writer.header()
        writer.nodes(
            Set(nodes).union(places.keys).sorted().map {
                PBFNode(id: $0, lat: spot($0).lat, lon: spot($0).lon, tags: places[$0].map { [$0] } ?? [])
            }
        )
        writer.ways(ways.map { PBFWay(id: $0.id, refs: $0.refs, tags: $0.tags) })
        writer.relations(relations)
        try writer.finish()
        return try GroundIndex(
            extract: url,
            frame: BBox(minLon: 33, minLat: 44, maxLon: 35, maxLat: 45)
        )
    }

    /// Roads with the dates of their edits, and nameless ways of relations with theirs.
    func dated(
        ways: [(id: Int64, refs: [Int64], edited: Int64?)],
        relations: [(id: Int64, way: Int64, edited: Int64?)] = []
    ) throws -> URL {
        func packed(_ values: [Int64]) -> [UInt8] {
            var writer = ProtoWriter(), last: Int64 = 0
            for value in values {
                writer.zigzag(value - last)
                last = value
            }
            return writer.bytes
        }
        func info(_ edited: Int64?, _ element: inout ProtoWriter) {
            guard let edited else { return }
            element.message(PBFSchema.elementInfo) { $0.varintField(PBFSchema.infoDate, edited) }
        }
        let nodes = Set(ways.flatMap(\.refs)).sorted(), bare = Set(relations.map(\.way))
        var header = ProtoWriter(), block = ProtoWriter()
        for feature in PBFSchema.requiredFeatures { header.stringField(PBFSchema.headerRequiredFeature, feature) }
        block.message(PBFSchema.stringTable) { table in
            for word in ["", "highway", "road", "type", "multipolygon", "natural", "wood"] {
                table.stringField(PBFSchema.stringEntry, word)
            }
        }
        block.message(PBFSchema.primitiveGroup) { group in
            group.message(PBFSchema.groupDense) { dense in
                dense.bytesField(PBFSchema.denseID, packed(nodes))
                dense.bytesField(PBFSchema.denseLat, packed(nodes.map { Int64((spot($0).lat * 1e7).rounded()) }))
                dense.bytesField(PBFSchema.denseLon, packed(nodes.map { Int64((spot($0).lon * 1e7).rounded()) }))
            }
            for way in ways {
                group.message(PBFSchema.groupWays) { out in
                    out.varintField(PBFSchema.elementID, way.id)
                    if !bare.contains(way.id) {
                        out.bytesField(PBFSchema.elementKeys, [1])
                        out.bytesField(PBFSchema.elementVals, [2])
                    }
                    info(way.edited, &out)
                    out.bytesField(PBFSchema.wayRefs, packed(way.refs))
                }
            }
            for relation in relations {
                group.message(PBFSchema.groupRelations) { out in
                    out.varintField(PBFSchema.elementID, relation.id)
                    out.bytesField(PBFSchema.elementKeys, [3, 5])
                    out.bytesField(PBFSchema.elementVals, [4, 6])
                    info(relation.edited, &out)
                    out.bytesField(PBFSchema.memberRoles, [0])
                    out.bytesField(PBFSchema.memberIDs, packed([relation.way]))
                    out.bytesField(PBFSchema.memberKinds, [1])
                }
            }
        }
        let url = folder.appendingPathComponent("dated.osm.pbf")
        try FileTools.write(
            Data(
                PBFBytes.rawBlob(kind: "OSMHeader", payload: header.bytes)
                    + PBFBytes.rawBlob(kind: "OSMData", payload: block.bytes)
            ),
            to: url
        )
        return url
    }

    func named(_ cells: [Int64], in index: GroundIndex, ring: Bool = false) -> Int64? {
        ElementMatcher.ways(of: cells.map(cell), in: index, ring: ring).first
            .map { index.ways[Int($0.slot)].id }
    }
}

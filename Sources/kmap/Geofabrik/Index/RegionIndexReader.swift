import Foundation

/// Reads the index of Geofabrik, which is GeoJSON.
enum RegionIndexReader {
    static func tree(from data: Data) throws -> RegionTree {
        guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any],
            let features = root["features"] as? [[String: Any]]
        else { throw RegionIndexError.malformed("no features array") }
        let tree = RegionTree(features.compactMap(region))
        guard !tree.regions.isEmpty, !tree.rootIDs.isEmpty else {
            throw RegionIndexError.malformed("parsed \(tree.regions.count) regions, \(tree.rootIDs.count) roots")
        }
        return tree
    }

    private static func region(_ feature: [String: Any]) -> Region? {
        guard let properties = feature["properties"] as? [String: Any], let id = properties["id"] as? String,
            let name = properties["name"] as? String
        else { return nil }
        let urls = properties["urls"] as? [String: Any]
        let outline = (feature["geometry"] as? [String: Any])?["coordinates"].map(GeoJSONRings.init)
        let boxes = outline?.boxes ?? []
        return Region(
            id: id,
            name: RegionName.plain(name),
            parentID: properties["parent"] as? String,
            pbfURL: (urls?["pbf"] as? String).flatMap { URL(string: $0) },
            bbox: boxes.reduce(.empty) { $0.union($1) },
            boxes: boxes,
            rings: outline?.rings ?? []
        )
    }
}

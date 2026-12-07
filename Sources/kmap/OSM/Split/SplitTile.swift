import Foundation

struct SplitTile {
    var mapID: String
    var area: TileArea
    var nodes: Int

    var fileName: String { Self.fileName(mapID) }

    static func fileName(_ mapID: String) -> String { "\(mapID).osm.pbf" }
}

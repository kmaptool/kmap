import Foundation

struct MapTile {
    let mapID: String
    let area: TileArea
    let description: String
    let input: URL

    var bbox: BBox { area.bbox }

    var arguments: String { "mapname: \(mapID)\ndescription: \(description)\ninput-file: \(input.path)" }
}

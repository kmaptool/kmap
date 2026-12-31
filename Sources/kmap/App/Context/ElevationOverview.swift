import Foundation

struct ElevationOverview {
    var tiles = 0
    var bytes: Int64 = 0
    var sources: [String] = []
    var any = false

    static func sample(_ root: URL = Paths.hgtCache) -> ElevationOverview {
        let found = CacheClearing.preview(root, elevation: true)
        return ElevationOverview(
            tiles: found.files,
            bytes: found.bytes,
            sources: CacheInventory.sourcesHoldingTiles(root),
            any: found.any
        )
    }
}

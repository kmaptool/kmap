import Foundation

final class DEMTileLists: Sendable {
    private let lists = Locked<[String: Set<String>?]>([:])

    static func published(
        _ cells: [(lat: Int, lon: Int)],
        in list: Set<String>?
    ) -> (asked: [(lat: Int, lon: Int)], unpublished: Int) {
        guard let list else { return (cells, 0) }
        let asked = cells.filter { list.contains(HGTName.of(lat: $0.lat, lon: $0.lon)) }
        return (asked, cells.count - asked.count)
    }

    func share(_ source: any DEMTileSource, of wanted: [(lat: Int, lon: Int)]) async -> DEMTileShare {
        var share = DEMTileShare()
        share.unconverted = wanted.filter { !FileTools.exists(source.cachedTile(lat: $0.lat, lon: $0.lon)) }
        share.missing = share.unconverted.filter { !FileTools.exists(source.downloadedTif(lat: $0.lat, lon: $0.lon)) }
        // A cached build works offline.
        guard !share.missing.isEmpty else { return share }
        let list = await list(of: source)
        share.listed = list != nil
        (share.asked, share.unpublished) = Self.published(share.missing, in: list)
        return share
    }

    private func list(of source: any DEMTileSource) async -> Set<String>? {
        if let kept = lists.withLock({ $0[source.sourceID] }) { return kept }
        let list = await ElevationCost.tileCoverage(source)
        lists.withLock { $0[source.sourceID] = list }
        return list
    }
}

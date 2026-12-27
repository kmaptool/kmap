import Foundation

/// The lists of the cells of sources, each read once a build.
final class DEMTileLists: Sendable {
    private let read: @Sendable (any DEMTileSource) async -> Set<DegreeCell>?
    private let lists = Locked<[String: Set<DegreeCell>?]>([:])

    init(
        read: @escaping @Sendable (any DEMTileSource) async -> Set<DegreeCell>? = {
            await DEMTileList(source: $0).cells()
        }
    ) {
        self.read = read
    }

    func share(_ source: any DEMTileSource, of wanted: [DegreeCell]) async -> DEMTileShare {
        var share = DEMTileShare()
        share.unconverted = wanted.filter { !source.has($0) }
        for cell in share.unconverted {
            if FileTools.exists(source.downloadedTif(cell)) {
                share.kept.append(cell)
            } else {
                share.missing.append(cell)
            }
        }
        share.asked = share.missing
        // A cached build works offline.
        guard !share.missing.isEmpty, let list = await list(of: source) else { return share }
        share.listed = true
        share.asked = share.missing.filter(list.contains)
        return share
    }

    private func list(of source: any DEMTileSource) async -> Set<DegreeCell>? {
        if let kept = lists.withLock({ $0[source.sourceID] }) { return kept }
        let list = await read(source)
        // A stopped read is no answer.
        if !Task.isCancelled { lists.withLock { $0[source.sourceID] = list } }
        return list
    }
}

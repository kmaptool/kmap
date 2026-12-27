enum DEMSources {
    static let tiled: [any DEMTileSource] = [CopernicusDEM.glo30, CopernicusDEM.glo90, FABDEM.v12]
    static let all: [any DEMSource] = tiled + [GEDTM30.v12] + ViewfinderDEM.allCases

    /// Folders of the cache that no source fills any more. Clearing the cache empties them, and no
    /// build reads them.
    static let unfilledFolders = ["SRTM1", "SRTM3", "ALOS1", "ALOS3"]

    static func named(_ id: String) -> (any DEMSource)? {
        all.first { $0.sourceID == id }
    }
}

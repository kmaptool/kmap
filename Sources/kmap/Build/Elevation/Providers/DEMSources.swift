import Foundation

/// Every source kmap reads itself, found by id.
enum DEMSources {
    static let tiled: [any DEMTileSource] = CopernicusDEM.flavors + [FABDEM.v12]
    static let all: [any DEMSource] = tiled + [GEDTM30.v12]

    /// Matched by whole id, never by prefix: "copernicus1" must not select "copernicus".
    static func named(_ id: String) -> (any DEMSource)? {
        all.first { $0.sourceID == id }
    }

    static func tiled(_ id: String) -> (any DEMTileSource)? {
        tiled.first { $0.sourceID == id }
    }

    /// The ids a source list may name: these and the 2 Viewfinder resolutions.
    static let knownIDs = all.map(\.sourceID) + [1, 3].map(ViewfinderDEM.sourceID)

    /// The names in a source list that are no source.
    static func unknownIDs(in csv: String) -> [String] {
        CopernicusDEM.canonicalSourceList(csv).split(separator: ",").map(String.init).filter { !knownIDs.contains($0) }
    }

    /// `knownIDs` as a sentence ends a refusal.
    static var knownIDsSaid: String {
        knownIDs.dropLast().joined(separator: ", ") + " or " + (knownIDs.last ?? "")
    }

    /// Cache folders no source fills: a clear empties them, no build reads them.
    static let unfilledFolders = ["SRTM1", "SRTM3", "ALOS1", "ALOS3"]
}

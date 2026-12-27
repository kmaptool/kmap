import Foundation

/// Viewfinder Panoramas, by arc-seconds. Published as archives of a zone each.
enum ViewfinderDEM: Int, DEMSource, CaseIterable {
    case oneArcSecond = 1
    case threeArcSeconds = 3

    var sourceID: String { "view\(rawValue)" }
    var directoryName: String { "VIEW\(rawValue)" }
    var label: String { "Viewfinder" }
    var grid: HGTGrid { HGTGrid(step: rawValue) }
    var kind: DEMSourceKind { .viewfinder(self) }

    /// Which archive has which cell.
    var indexFile: URL { Paths.hgtCache.appendingPathComponent("viewfinderHgtIndex_\(rawValue).txt") }

    /// As pyhgtmap numbers it: it rebuilds an index of another version, and the cache may be
    /// shared.
    var indexVersion: Int {
        switch self {
        case .oneArcSecond: 2
        case .threeArcSeconds: 4
        }
    }

    var coveragePage: URL? {
        URL(string: "https://viewfinderpanoramas.org/Coverage%20map%20viewfinderpanoramas_org\(rawValue).htm")
    }
}

import Foundation

/// The coastlines, or the boundaries of the address search.
struct DataPack: Equatable {
    /// A smaller file is what remains of a download.
    static let smallestPack: Int64 = 1_000_000

    static let sea = DataPack(
        id: .sea,
        url: URL(string: "https://www.thkukuk.de/osm/data/sea-latest.zip")!,
        file: Paths.seaData,
        what: "coastline data",
        withoutIt: "the coastline comes from the extract and can flood inland at low zoom"
    )

    static let bounds = DataPack(
        id: .bounds,
        url: URL(string: "https://www.thkukuk.de/osm/data/bounds-latest.zip")!,
        file: Paths.boundsData,
        what: "boundary data",
        withoutIt: "the city and region on an address are a best guess"
    )

    static let all: [DataPack] = [sea, bounds]

    let id: ToolID
    let url: URL
    let file: URL
    let what: String
    /// For the log of a build.
    let withoutIt: String

    /// Whole: mkgmap ends the build at a damaged one.
    var isInstalled: Bool { Self.isPack(target) }

    /// The file a link leads to.
    var target: URL { FileTools.resolvingLinks(file) }

    /// Whether a file that came may take the place of a pack.
    static func isPack(_ file: URL) -> Bool { FileTools.size(of: file) > smallestPack && ZipFile.isWhole(file) }

    static func named(_ id: ToolID) -> DataPack? { all.first { $0.id == id } }
}

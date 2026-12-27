import Foundation

/// The anchors of the patch are of this revision.
enum MkgmapRelease {
    static let download = PinnedDownload(
        url: URL(string: "https://www.mkgmap.org.uk/download/mkgmap-r4924.zip")!,
        sha256: "b2170799b61a95d4fc258e8e4fb4e21396809e0390789178f94c77109f8e0d84"
    )

    /// By revision.
    static let sources: [String: PinnedDownload] = [
        "4924": PinnedDownload(
            url: URL(string: "https://www.mkgmap.org.uk/download/mkgmap-r4924-src.zip")!,
            sha256: "6738fb14e5a6f5ab85b99445d82e0d162f51844c50052c71fd29387b3021cdbb"
        )
    ]

    static let jarName = "mkgmap.jar"

    static var folder: URL { Paths.tools.appendingPathComponent("mkgmap", isDirectory: true) }

    static var jar: URL { folder.appendingPathComponent(jarName) }

    /// Whether a file is the source of a release that no patch is built from any more.
    static func isOldSource(_ name: String) -> Bool {
        name.wholeMatch(of: #/mkgmap-r\d+-src\.zip/#) != nil && !sources.values.contains { $0.file == name }
    }
}

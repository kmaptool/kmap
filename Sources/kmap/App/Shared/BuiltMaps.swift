import Foundation

/// The maps in the output folder: card files and BaseCamp folders, in the folder itself and 1 level
/// down.
enum BuiltMaps {
    static let extensions = ["img", "gmap"]

    static func outputs(under root: URL) -> [URL] {
        func outputs(in dir: URL) -> [URL] {
            extensions.flatMap { FolderListing.contents(of: dir, extension: $0) }
        }
        var found = outputs(in: root)
        for entry in FolderListing.contents(of: root)
        where entry.pathExtension.lowercased() != "gmap" && FileTools.isDirectory(entry) {
            found.append(contentsOf: outputs(in: entry))
        }
        return found
    }
}

import Foundation

/// mkgmap's log of the files it packs, each indented 2 spaces.
enum MkgmapFiles {
    static let name = "kmap-files.log"

    static func packedCount(in directory: URL) -> Int {
        guard let data = try? Data(contentsOf: directory.appendingPathComponent(name)) else { return 0 }
        return String(decoding: data, as: UTF8.self).split(separator: "\n").filter { $0.hasPrefix("  ") }.count
    }

    /// Each file once, each map again for the overview.
    static func expectedMentions(of files: [URL]) -> Int {
        files.count + files.filter { $0.pathExtension.lowercased() == "img" }.count
    }

    static func clear(in directory: URL) {
        FileTools.removeIfPresent(directory.appendingPathComponent(name))
        FileTools.removeIfPresent(directory.appendingPathComponent(name + ".lck"))
    }
}

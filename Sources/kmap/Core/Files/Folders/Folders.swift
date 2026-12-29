import Foundation

enum Folders {
    /// Ignores errors.
    static func ensure(_ url: URL) { try? make(url) }

    /// Where there is none. Called before a write, whose error would be only of a missing file and
    /// not of a full disk.
    static func make(_ url: URL) throws {
        // A link to a folder counts.
        if FileTools.isDirectory(url) { return }
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    }

    /// Hidden files count. False where the folder cannot be read.
    static func isEmpty(_ url: URL) -> Bool {
        FileTools.isDirectoryItself(url)
            && (try? FileManager.default.contentsOfDirectory(atPath: url.path))?.isEmpty == true
    }

    /// No link, junction or mount.
    static func isPlain(_ entry: URL, in folder: URL) -> Bool {
        let place = FileTools.resolvingLinks(folder).appendingPathComponent(entry.lastPathComponent)
        return FileTools.isDirectoryItself(entry) && FileTools.resolvingLinks(entry).path == place.path
            && Volume.same(entry, folder)
    }

    /// The sum of the files, or the size of a file: a BaseCamp map is a folder, others are files.
    static func size(of url: URL) -> Int64 {
        guard FileTools.isDirectory(url) else { return FileTools.size(of: url) }
        return size(of: url) { _ in true }
    }

    /// Without the files that have another name elsewhere, whose space is not freed.
    static func sizeFreed(byRemoving folder: URL) -> Int64 {
        size(of: folder) { ($0[.referenceCount] as? NSNumber)?.intValue ?? 1 < 2 }
    }

    private static func size(of url: URL, where isCounted: ([FileAttributeKey: Any]) -> Bool) -> Int64 {
        guard let walker = FileManager.default.enumerator(at: url, includingPropertiesForKeys: nil) else { return 0 }
        var total: Int64 = 0
        // 1 call per item; a link is counted as itself.
        for case let item as URL in walker {
            guard let attributes = try? FileManager.default.attributesOfItem(atPath: item.path),
                attributes[.type] as? FileAttributeType != .typeDirectory, isCounted(attributes),
                let bytes = attributes[.size] as? NSNumber
            else { continue }
            total += bytes.int64Value
        }
        return total
    }
}

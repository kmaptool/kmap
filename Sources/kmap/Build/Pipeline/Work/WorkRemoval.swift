import Foundation

/// Renamed before removal, so that an unfinished one is known by its name.
enum WorkRemoval {
    private static let prefix = ".kmap-swept-"

    /// - Returns: the bytes freed.
    static func remove(_ folder: URL) -> Int64 {
        let going = setAside(folder) ?? folder, size = Folders.sizeFreed(byRemoving: going)
        return (try? FileTools.remove(going)) == nil ? 0 : size
    }

    /// The folder under its new name, or nil where it has that already or cannot be renamed.
    static func setAside(_ folder: URL) -> URL? {
        guard !folder.lastPathComponent.hasPrefix(prefix) else { return nil }
        let aside = folder.deletingLastPathComponent()
            .appendingPathComponent(prefix + UUID().uuidString.prefix(8), isDirectory: true)
        return (try? FileTools.rename(folder, to: aside)) == nil ? nil : aside
    }

    /// Removes what removals cut short have left in the root.
    static func finish(in root: URL) -> Int64 {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: root.path)) ?? []
        return names.filter { $0.hasPrefix(prefix) }.reduce(0) { $0 + remove(root.appendingPathComponent($1)) }
    }
}

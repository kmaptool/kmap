import Foundation

/// A map of the library: a card file, or a BaseCamp folder.
struct BuiltMap {
    let url: URL
    let bytes: Int64
    let modified: Date?
    /// Empty for a file without a date.
    let shownDate: String

    init(_ url: URL) {
        self.url = url
        bytes = Folders.size(of: url)
        modified = FileTools.modified(of: url)
        shownDate = modified.map { Fmt.timestamp($0) } ?? ""
    }

    /// Newest first.
    static func all(under root: URL) -> [BuiltMap] {
        MapOutputs.found(under: root)
            .map(BuiltMap.init)
            .sorted { ($0.modified ?? .distantPast) > ($1.modified ?? .distantPast) }
    }

    /// With the folder, except for a map in `root` itself.
    func name(under root: URL) -> String {
        let folder = url.deletingLastPathComponent()
        return folder.path == root.path ? url.lastPathComponent : folder.lastPathComponent + "/" + url.lastPathComponent
    }

    /// Refused while a build writes into the folder.
    func delete() throws {
        let folder = url.deletingLastPathComponent()
        Folders.ensure(Paths.locks)
        guard let held = HeldLock(trying: FolderLock.url(FolderLock.outputPrefix, for: folder)) else {
            throw BuiltMapError.beingWritten(folder)
        }
        defer { withExtendedLifetime(held) {} }
        guard held.isHeld else { throw BuiltMapError.noLocks }
        do {
            try FileTools.remove(url)
        } catch {
            throw BuiltMapError.notDeleted(error)
        }
    }
}

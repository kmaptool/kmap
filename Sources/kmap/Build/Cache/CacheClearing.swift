import Foundation

/// Deletes only kmap's own files, by name and place: a cache may be a person's disk or a link to
/// it.
enum CacheClearing {
    /// What a clear would delete, and whether anything at all: a mark may weigh 0.
    static func preview(
        _ cache: URL,
        elevation: Bool,
        index: URL = Paths.indexCache
    ) -> (files: Int, bytes: Int64, any: Bool) {
        let found = entries(cache, elevation: elevation, index: index)
        let counted = CacheInventory.tally(found, elevation: elevation)
        return (counted.files, counted.bytes, !found.isEmpty)
    }

    /// - Returns: what was deleted, without the files that could not be.
    static func clear(_ cache: URL, elevation: Bool, index: URL = Paths.indexCache) -> (files: Int, bytes: Int64) {
        let found = entries(cache, elevation: elevation, index: index)
        let before = CacheInventory.tally(found, elevation: elevation)
        for entry in found { FileTools.removeIfPresent(entry) }
        let after = CacheInventory.tally(found.filter(FileTools.exists), elevation: elevation)
        return (before.files - after.files, before.bytes - after.bytes)
    }

    private static func entries(_ cache: URL, elevation: Bool, index: URL) -> [URL] {
        CacheInventory.folders(cache, elevation: elevation).flatMap {
            CacheInventory.ownEntries(
                among: CacheInventory.contents($0.folder),
                in: $0.folder,
                kind: $0.kind,
                index: index
            )
        }
    }
}

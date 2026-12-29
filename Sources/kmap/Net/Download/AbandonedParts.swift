import Foundation

/// Files of downloads that will not be resumed.
enum AbandonedParts {
    private static let usualAge: TimeInterval = 14 * .day

    /// Removes the parts of downloads that will not be resumed, the newest older than `age`, with
    /// their layouts. A running download stays.
    /// - Returns: the bytes freed.
    @discardableResult
    static func sweep(
        in directory: URL,
        olderThan age: TimeInterval = usualAge,
        now: Date = Date(),
        topOnly: Bool = false,
        whose isOwn: (URL) -> Bool = { _ in true }
    ) -> Int64 {
        let directory = FileTools.resolvingLinks(directory)
        let found: [URL]
        if topOnly {
            found = (try? FolderListing.entries(of: directory)) ?? []
        } else {
            guard
                let walker = FileManager.default.enumerator(
                    at: directory,
                    includingPropertiesForKeys: nil,
                    options: [.skipsHiddenFiles]
                )
            else { return 0 }
            found = walker.compactMap { $0 as? URL }
        }
        return sweep(among: found, olderThan: age, now: now, whose: isOwn)
    }

    /// The same among listed files.
    static func sweep(
        among found: [URL],
        olderThan age: TimeInterval = usualAge,
        now: Date = Date(),
        whose isOwn: (URL) -> Bool
    ) -> Int64 {
        var freed: Int64 = 0
        let parts = found.filter {
            PartFiles.isPart($0) && isOwn($0) && FileTools.isRegularFile($0)
        }
        for (destination, parts) in Dictionary(grouping: parts, by: { $0.deletingPathExtension() }) {
            let layout = PartFiles(destination: destination).layout.lastPathComponent
            let data = parts.filter { $0.lastPathComponent != layout }
            func isAbandoned() -> Bool {
                (data.isEmpty ? parts : data).allSatisfy {
                    now.timeIntervalSince(FileTools.modified(of: $0) ?? now) > age
                }
            }
            freed += remove(parts, of: destination, where: isAbandoned)
        }
        return freed
    }

    /// Removes whole downloads that a stopped run did not move into place. One in use by a kmap
    /// stays.
    /// - Returns: the bytes freed.
    static func sweep(whole files: [URL], now: Date = Date()) -> Int64 {
        files.filter(FileTools.isRegularFile).reduce(0) { freed, file in
            freed
                + remove([file], of: file) {
                    FileTools.modified(of: file).map { now.timeIntervalSince($0) > usualAge } ?? false
                }
        }
    }

    /// Checked again under the lock, as a download may have begun meanwhile.
    private static func remove(_ files: [URL], of destination: URL, where isAbandoned: () -> Bool) -> Int64 {
        guard isAbandoned() else { return 0 }
        Folders.ensure(Paths.locks)
        guard let lock = HeldLock(trying: DownloadLock.file(for: destination)), lock.isHeld, isAbandoned() else {
            return 0
        }
        return withExtendedLifetime(lock) {
            files.reduce(0) { freed, file in
                let size = FileTools.size(of: file)
                FileTools.removeIfPresent(file)
                return freed + size
            }
        }
    }
}

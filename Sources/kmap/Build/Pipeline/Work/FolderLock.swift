import Foundation

/// Among kmap's own locks, where locking works, not in a folder that may be on a network share.
enum FolderLock {
    static let workPrefix = "work-"
    static let outputPrefix = "output-"

    private static let oldAfter: TimeInterval = 2 * 86_400

    static func url(_ prefix: String, for folder: URL) -> URL {
        let path = PathResolution.comparable(folder)
        return Paths.locks.appendingPathComponent(
            "\(prefix)\(String(TypLibrary.fingerprint(Data(path.utf8)), radix: 16)).lock"
        )
    }

    /// Those of past days. A held one stays, as do kmap's fixed locks.
    static func removeOld(in locks: URL = Paths.locks, now: Date = Date()) {
        let entries = (try? FileManager.default.contentsOfDirectory(at: locks, includingPropertiesForKeys: nil)) ?? []
        for entry in entries
        where [workPrefix, outputPrefix, Downloader.lockPrefix].contains(where: {
            entry.lastPathComponent.hasPrefix($0)
        }) {
            guard let changed = FileTools.modified(of: entry), now.timeIntervalSince(changed) > oldAfter else {
                continue
            }
            // A lock refused by rights is another user's leftover and goes too. Not bound, so
            // `held = nil` releases it.
            var held = HeldLock(trying: entry)
            guard held?.isHeld == true || held?.refused == true else { continue }
            #if os(Windows)
            // Let go first: Windows removes no file held open.
            held = nil
            FileTools.removeIfPresent(entry)
            #else
            // Still held, so no one locks the old file in between.
            FileTools.removeIfPresent(entry)
            held = nil
            #endif
        }
    }
}
